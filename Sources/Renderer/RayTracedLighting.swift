import Metal
import simd

/// Lights a frame by hardware ray tracing (RayTracing.metal says how): a raster pass writes
/// each pixel's surface, then a compute kernel traces paths from it in batches, adding up the
/// light in a 32-bit float image that the tone-mapping pass then reads in place of the
/// studio-lit one.
final class RayTracedLighting {
    static let positionFormat = MTLPixelFormat.rgba32Float
    static let surfaceFormat = MTLPixelFormat.rgba16Float
    static let lightFormat = MTLPixelFormat.rgba32Float

    /// Paths per pixel in one command buffer. A long command buffer can trip macOS's GPU
    /// watchdog, so a still of hundreds of samples a pixel is split into many short ones.
    static let samplesPerBatch = 16

    private let device: MTLDevice
    private let gBufferPipeline: MTLRenderPipelineState
    private let tracePipeline: MTLComputePipelineState
    let structures: SceneAccelerationStructures
    /// The surface images and the light image, by size: one set per target size in use.
    private var targets: [SIMD2<Int>: Targets] = [:]

    struct Targets {
        let position: MTLTexture
        let normal: MTLTexture
        let specular: MTLTexture
        let diffuse: MTLTexture
        let light: MTLTexture
    }

    init(device: MTLDevice, library: MTLLibrary) throws {
        guard device.supportsRaytracing else { throw RendererError.noRayTracing }
        let gBuffer = MTLRenderPipelineDescriptor()
        gBuffer.vertexFunction = library.makeFunction(name: "meshVertex")
        gBuffer.fragmentFunction = library.makeFunction(name: "gBufferFragment")
        gBuffer.colorAttachments[0].pixelFormat = Self.positionFormat
        for i in 1...3 { gBuffer.colorAttachments[i].pixelFormat = Self.surfaceFormat }
        gBuffer.depthAttachmentPixelFormat = FrameRenderer.depthPixelFormat
        guard let trace = library.makeFunction(name: "traceStudioLight") else {
            throw RendererError.setupFailed("ray-tracing kernel")
        }
        self.device = device
        gBufferPipeline = try device.makeRenderPipelineState(descriptor: gBuffer)
        tracePipeline = try device.makeComputePipelineState(function: trace)
        structures = SceneAccelerationStructures(device: device)
    }

    /// Encodes the whole lighting of one frame, in as many command buffers as its samples need,
    /// committing all but the last once every one is encoded (so a failure part-way commits
    /// nothing); returns the light image and the command buffers, the last still open for the
    /// tone-mapping pass. `scene` must have items: the acceleration structure needs one.
    func encode(_ scene: RenderScene, meshes: [GPUMesh], environment: StudioEnvironment,
                frame: FrameUniforms, depth: MTLTexture?, width: Int, height: Int,
                samplesPerPixel: Int, queue: MTLCommandQueue,
                depthState: MTLDepthStencilState) throws -> (light: MTLTexture, commandBuffers: [MTLCommandBuffer]) {
        try structures.buildMissing(for: meshes, queue: queue)
        let targets = try targets(width: width, height: height)
        guard let first = queue.makeCommandBuffer() else { throw RendererError.setupFailed("command buffer") }
        let frameStructure = try structures.encodeFrame(scene.items, into: first)
        try encodeSurfaces(scene, meshes: meshes, frame: frame, depth: depth, targets: targets,
                           depthState: depthState, into: first)

        var uniforms = TraceUniforms(cameraPosition: frame.cameraPosition, environmentTurn: frame.environmentTurn,
                                     prefilteredLevels: frame.prefilteredLevels, firstSample: 0, sampleCount: 0,
                                     totalSamples: UInt32(max(samplesPerPixel, 1)))
        var irradiance = environment.irradiance
        var commandBuffers = [first]
        var start = 0
        repeat {
            let commandBuffer: MTLCommandBuffer
            if start == 0 {
                commandBuffer = first
            } else {
                guard let next = queue.makeCommandBuffer() else { throw RendererError.setupFailed("command buffer") }
                commandBuffer = next
                commandBuffers.append(next)
            }
            uniforms.firstSample = UInt32(start)
            uniforms.sampleCount = UInt32(min(Self.samplesPerBatch, Int(uniforms.totalSamples) - start))
            guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
                throw RendererError.setupFailed("ray-tracing encoder")
            }
            encoder.setComputePipelineState(tracePipeline)
            for (i, texture) in [targets.position, targets.normal, targets.specular, targets.diffuse,
                                 targets.light, environment.prefiltered, environment.dfg].enumerated() {
                encoder.setTexture(texture, index: i)
            }
            encoder.setBytes(&uniforms, length: MemoryLayout<TraceUniforms>.stride, index: 0)
            encoder.setBytes(&irradiance, length: MemoryLayout<SIMD4<Float>>.stride * irradiance.count, index: 1)
            encoder.setAccelerationStructure(frameStructure.structure, bufferIndex: 2)
            encoder.setBuffer(frameStructure.instances, offset: 0, index: 3)
            encoder.setBuffer(structures.meshReferences, offset: 0, index: 4)
            // Reached only through the structures and the mesh references, so made resident by hand.
            encoder.useResources(structures.builtStructures, usage: .read)
            encoder.useResources(meshes.flatMap { [$0.vertices, $0.indices] }, usage: .read)
            encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            encoder.endEncoding()
            start += Int(uniforms.sampleCount)
        } while start < Int(uniforms.totalSamples)
        commandBuffers.dropLast().forEach { $0.commit() }
        return (targets.light, commandBuffers)
    }

    /// The raster pass writing each pixel's surface.
    private func encodeSurfaces(_ scene: RenderScene, meshes: [GPUMesh], frame: FrameUniforms, depth: MTLTexture?,
                                targets: Targets, depthState: MTLDepthStencilState,
                                into commandBuffer: MTLCommandBuffer) throws {
        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [targets.position, targets.normal, targets.specular, targets.diffuse].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].storeAction = .store
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        }
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw RendererError.setupFailed("surface encoder")
        }
        var frame = frame
        encoder.setRenderPipelineState(gBufferPipeline)
        encoder.setDepthStencilState(depthState)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        for item in scene.items {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, material: item.material)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                                          indexBuffer: mesh.indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// The images for a target of this size, made on first use; emptied past a few sizes, as
    /// `FrameRenderer`'s scene targets are.
    private func targets(width: Int, height: Int) throws -> Targets {
        let size = SIMD2(width, height)
        if let existing = targets[size] { return existing }
        if targets.count >= 4 { targets.removeAll() }
        func make(_ format: MTLPixelFormat, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                      height: height, mipmapped: false)
            descriptor.usage = usage
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError.setupFailed("ray-tracing texture")
            }
            return texture
        }
        let made = Targets(position: try make(Self.positionFormat, [.renderTarget, .shaderRead]),
                           normal: try make(Self.surfaceFormat, [.renderTarget, .shaderRead]),
                           specular: try make(Self.surfaceFormat, [.renderTarget, .shaderRead]),
                           diffuse: try make(Self.surfaceFormat, [.renderTarget, .shaderRead]),
                           light: try make(Self.lightFormat, [.shaderRead, .shaderWrite]))
        targets[size] = made
        return made
    }
}

/// Twin of `TraceUniforms` in RayTracing.metal.
struct TraceUniforms {
    var cameraPosition: SIMD3<Float>
    var environmentTurn: Float
    var prefilteredLevels: Float
    var firstSample: UInt32
    var sampleCount: UInt32
    var totalSamples: UInt32
}

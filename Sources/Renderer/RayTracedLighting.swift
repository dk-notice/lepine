import Metal
import simd

/// Lights a frame by hardware ray tracing (RayTracing.metal says how): a raster pass writes
/// each pixel's surface, then a compute kernel traces paths from it in batches, adding up the
/// light in a 32-bit float image that the tone-mapping pass then reads in place of the
/// studio-lit one. Window frames (`Lighting.live`, step 7b-2) use the same passes at a few samples
/// a pixel, with motion vectors and the images MetalFX's denoiser reads.
final class RayTracedLighting {
    static let positionFormat = MTLPixelFormat.rgba32Float
    static let surfaceFormat = MTLPixelFormat.rgba16Float
    static let lightFormat = MTLPixelFormat.rgba32Float
    /// Window frames' light: the format the denoiser takes.
    static let liveLightFormat = TemporalDenoiser.colorFormat
    static let depthsFormat = MTLPixelFormat.rg32Float

    /// Paths per pixel in one command buffer. A long command buffer can trip macOS's GPU
    /// watchdog, so a still of hundreds of samples a pixel is split into many short ones.
    static let samplesPerBatch = 16

    private let device: MTLDevice
    private let gBufferPipeline: MTLRenderPipelineState
    private let tracePipeline: MTLComputePipelineState
    let accumulatePipeline: MTLComputePipelineState
    let structures: SceneAccelerationStructures
    /// The surface and light images for the two sizes drawn most recently: about 98 bytes a
    /// pixel, near 1 GB each for a 4080 × 2422 window (`targets(width:height:)` says why two).
    private var targets: [SIMD2<Int>: Targets] = [:]
    /// The kept sizes, least recently used first.
    private var targetSizes: [SIMD2<Int>] = []

    struct Targets {
        let position: MTLTexture
        let normal: MTLTexture
        let specular: MTLTexture
        let diffuse: MTLTexture
        let motion: MTLTexture
        let roughness: MTLTexture
        let specularAlbedo: MTLTexture
        /// View depth now and last frame, for the accumulation; 0 where nothing is drawn.
        let depths: MTLTexture
        /// Kept after the surface pass, for the denoiser (a still's depth needn't outlive it).
        let depth: MTLTexture
        let light: MTLTexture
        let liveLight: MTLTexture
        /// Window frames' studio-only light of the visible surface, for the accumulation; alpha 0
        /// where a path crossed a moving part (`Request.moving`), 1 elsewhere.
        let studioLight: MTLTexture
    }

    /// What one frame asks of the tracing besides the scene.
    struct Request {
        var samplesPerPixel: Int
        /// Added to each path's number, so each window frame traces new rays.
        var sequenceOffset = 0
        /// A window frame: traced into `liveLight` (half floats, as the denoiser takes them)
        /// with the depth kept in `depth`; a still: `light` (full floats) and the pass's depth.
        var live = false
        /// Written to uncovered pixels in place of nothing, so the denoiser's output carries the
        /// background (it doesn't keep the marker the tone-mapping pass looks for), and a
        /// supersampled still blends it into its edges.
        var backgroundLight: SIMD4<Float>?
        /// A still drawn with each batch of paths at its own point in the pixel
        /// (`Supersampling`): the surfaces are drawn again before each batch, the camera shifted.
        /// Needs `backgroundLight`.
        var supersampled = false
        /// Also write the studio-only light, for the accumulation.
        var writesStudioLight = false
        /// Reflections of parts and the lamps' shadows (step 13a).
        var effects = LightingEffects.all
        /// This frame's unjittered camera, last frame's, and each item's transform last frame
        /// (in the items' order); for a still, this frame's again, so motion is zero.
        var viewProjection: simd_float4x4
        var previousViewProjection: simd_float4x4
        var previousTransforms: [simd_float4x4]
        /// A window frame's moving parts, for the accumulation: a pixel whose paths cross one is
        /// marked in `studioLight`'s alpha (step 14b-2). Only with `writesStudioLight`.
        var moving: [SweptCylinder] = []
        /// The frame's pass timestamps, if it is timed (`PassTimer`).
        var timing: PassTimestamps?
    }

    init(device: MTLDevice, library: MTLLibrary) throws {
        guard device.supportsRaytracing else { throw RendererError.noRayTracing }
        let gBuffer = MTLRenderPipelineDescriptor()
        gBuffer.vertexFunction = library.makeFunction(name: "surfaceVertex")
        gBuffer.fragmentFunction = library.makeFunction(name: "gBufferFragment")
        gBuffer.colorAttachments[0].pixelFormat = Self.positionFormat
        for i in 1...3 { gBuffer.colorAttachments[i].pixelFormat = Self.surfaceFormat }
        gBuffer.colorAttachments[4].pixelFormat = TemporalDenoiser.motionFormat
        gBuffer.colorAttachments[5].pixelFormat = TemporalDenoiser.roughnessFormat
        gBuffer.colorAttachments[6].pixelFormat = Self.surfaceFormat
        gBuffer.colorAttachments[7].pixelFormat = Self.depthsFormat
        gBuffer.depthAttachmentPixelFormat = FrameRenderer.depthPixelFormat
        guard let trace = library.makeFunction(name: "traceStudioLight"),
              let accumulate = library.makeFunction(name: "accumulateLight") else {
            throw RendererError.setupFailed("ray-tracing kernels")
        }
        self.device = device
        gBufferPipeline = try device.makeRenderPipelineState(descriptor: gBuffer)
        tracePipeline = try device.makeComputePipelineState(function: trace)
        accumulatePipeline = try device.makeComputePipelineState(function: accumulate)
        structures = SceneAccelerationStructures(device: device)
    }

    /// Encodes the whole lighting of one frame, in as many command buffers as its samples need,
    /// committing each as soon as the next is made; returns the images it used (the light is in
    /// `light` for a still, `liveLight` for a window frame), the command buffers, all but the
    /// last already committed, the last still open for the tone-mapping pass, and a buffer that
    /// holds, once they finish, how many paths were dropped as not finite (one `UInt32`,
    /// `traceStudioLight`; step 12-3). Committing as it
    /// goes matters: a command queue holds at most 64 uncommitted or unfinished buffers, so
    /// holding every batch back would make a still over 1024 samples wait forever for a 65th. A failure part-way leaves earlier batches running into images nobody reads.
    /// `scene` must have items: the acceleration structure needs one.
    func encode(_ scene: RenderScene, meshes: [GPUMesh], environment: StudioEnvironment,
                frame: FrameUniforms, depth: MTLTexture?, width: Int, height: Int,
                request: Request, queue: MTLCommandQueue,
                depthState: MTLDepthStencilState) throws -> (targets: Targets, commandBuffers: [MTLCommandBuffer],
                                                              badPaths: MTLBuffer) {
        try structures.buildMissing(for: meshes, queue: queue)
        // A new one each call: frames in flight each count their own.
        var zero: UInt32 = 0
        guard let badPaths = device.makeBuffer(bytes: &zero, length: 4, options: .storageModeShared) else {
            throw RendererError.setupFailed("bad-path counter")
        }
        let targets = try targets(width: width, height: height)
        let light = request.live ? targets.liveLight : targets.light
        guard let first = queue.makeReportingCommandBuffer() else { throw RendererError.setupFailed("command buffer") }
        let frameStructure = try structures.encodeFrame(scene.items, into: first, timing: request.timing)
        // The batches, each at one point in the pixel. A supersampled still spreads its samples
        // evenly over the same points as a studio-lit one (so the two lightings agree on edges),
        // each point's share split into batches of at most `samplesPerBatch`.
        let totalSamples = max(request.samplesPerPixel, 1)
        let points = request.supersampled ? min(Supersampling.stillPoints, totalSamples) : 1
        var batches: [(point: Int, samples: Int)] = []
        for point in 0..<points {
            var left = totalSamples / points + (point < totalSamples % points ? 1 : 0)
            while left > 0 {
                batches.append((point, min(Self.samplesPerBatch, left)))
                left -= batches.last!.samples
            }
        }
        func encodeSurfaces(point: Int, into commandBuffer: MTLCommandBuffer) throws {
            var shifted = frame
            if request.supersampled {
                shifted.viewProjection = FrameRenderer.jittered(frame.viewProjection,
                                                                by: Supersampling.offset(point, of: points),
                                                                width: width, height: height)
            }
            try self.encodeSurfaces(scene, meshes: meshes, environment: environment, frame: shifted,
                                    depth: request.live ? targets.depth : depth, targets: targets, request: request,
                                    depthState: depthState, into: commandBuffer)
        }
        try encodeSurfaces(point: 0, into: first)

        var uniforms = TraceUniforms(cameraPosition: frame.cameraPosition, environmentTurn: frame.environmentTurn,
                                     lightTurn: frame.lightTurn,
                                     prefilteredLevels: frame.prefilteredLevels, firstSample: 0, sampleCount: 0,
                                     totalSamples: UInt32(totalSamples),
                                     sequenceOffset: UInt32(truncatingIfNeeded: request.sequenceOffset),
                                     fillsBackground: request.backgroundLight == nil ? 0 : 1,
                                     writesStudioLight: request.writesStudioLight ? 1 : 0,
                                     tracesReflections: request.effects.reflections ? 1 : 0,
                                     lampCount: request.effects.lampShadows ? UInt32(environment.lampCount) : 0, lampPower: environment.lampPower,
                                     movingCount: UInt32(request.moving.count),
                                     background: request.backgroundLight ?? .zero)
        // Never empty: the kernel takes a buffer even when it reads none of it. Set as bytes
        // (Metal takes up to 4 KB that way): one cylinder an arbor, 64 bytes each.
        var moving = request.moving.isEmpty ? [SweptCylinder(base: .zero, radius: 0, axis: [0, 0, 1], start: 0, end: 0)]
                                            : request.moving
        let movingLength = MemoryLayout<SweptCylinder>.stride * moving.count
        guard movingLength <= 4096 else { throw RendererError.setupFailed("more moving arbors than fit in 4 KB") }
        var irradiance = environment.irradiance
        var commandBuffers = [first]
        var start = 0
        for (index, batch) in batches.enumerated() {
            let commandBuffer: MTLCommandBuffer
            if index == 0 {
                commandBuffer = first
            } else {
                let previous = commandBuffers.last!
                previous.commit()
                guard let next = queue.makeReportingCommandBuffer() else { throw RendererError.setupFailed("command buffer") }
                commandBuffer = next
                commandBuffers.append(next)
                // The surfaces again, only when this batch is at another point than the last, and
                // committed only once the GPU has finished tracing the last batch. Committed while
                // it was still tracing, about 1 still in 60 lost every hit of one batch (all its
                // rays found nothing: the shadows came out 1.8% too light) and about 1 in 150 hung
                // the GPU. Metal's hazard tracking, a wait for an `MTLEvent` on the GPU, and
                // declaring the acceleration structures used by the surface pass didn't stop it;
                // the CPU's wait did (`RepeatedRenderTests`; `docs/features/ray-tracing.md`). It
                // costs a gap of a fraction of a millisecond on the GPU at each of a still's new points.
                if batch.point != batches[index - 1].point {
                    previous.waitUntilCompleted()
                    try encodeSurfaces(point: batch.point, into: next)
                }
            }
            uniforms.firstSample = UInt32(start)
            uniforms.sampleCount = UInt32(batch.samples)
            guard let encoder = commandBuffer.makeComputeCommandEncoder(.rayTracing, timing: request.timing) else {
                throw RendererError.setupFailed("ray-tracing encoder")
            }
            encoder.setComputePipelineState(tracePipeline)
            for (i, texture) in [targets.position, targets.normal, targets.specular, targets.diffuse,
                                 light, environment.prefiltered, environment.dfg, targets.studioLight,
                                 targets.roughness].enumerated() {
                encoder.setTexture(texture, index: i)
            }
            encoder.setBytes(&uniforms, length: MemoryLayout<TraceUniforms>.stride, index: 0)
            encoder.setBytes(&irradiance, length: MemoryLayout<SIMD4<Float>>.stride * irradiance.count, index: 1)
            encoder.setAccelerationStructure(frameStructure.structure, bufferIndex: 2)
            encoder.setBuffer(frameStructure.instances, offset: 0, index: 3)
            encoder.setBuffer(structures.meshReferences, offset: 0, index: 4)
            encoder.setBuffer(badPaths, offset: 0, index: 5)
            encoder.setTexture(environment.lampSource, index: 9)
            encoder.setTexture(environment.lampPrefiltered, index: 10)
            encoder.setBuffer(environment.lampTexels, offset: 0, index: 6)
            encoder.setBuffer(environment.lampCumulative, offset: 0, index: 7)
            encoder.setBytes(&moving, length: movingLength, index: 8)
            // Reached only through the structures and the mesh references, so made resident by hand.
            encoder.useResources(structures.builtStructures, usage: .read)
            encoder.useResources(meshes.flatMap { [$0.vertices, $0.indices] }, usage: .read)
            encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            encoder.endEncoding()
            start += batch.samples
        }
        return (targets, commandBuffers, badPaths)
    }

    /// The raster pass writing each pixel's surface.
    private func encodeSurfaces(_ scene: RenderScene, meshes: [GPUMesh], environment: StudioEnvironment,
                                frame: FrameUniforms, depth: MTLTexture?, targets: Targets, request: Request,
                                depthState: MTLDepthStencilState, into commandBuffer: MTLCommandBuffer) throws {
        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [targets.position, targets.normal, targets.specular, targets.diffuse, targets.motion,
                             targets.roughness, targets.specularAlbedo, targets.depths].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].storeAction = .store
            pass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        }
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = request.live ? .store : .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = commandBuffer.makeRenderCommandEncoder(.surfaces, descriptor: pass,
                                                                   timing: request.timing) else {
            throw RendererError.setupFailed("surface encoder")
        }
        var frame = frame
        var motion = MotionUniforms(viewProjection: request.viewProjection,
                                    previousViewProjection: request.previousViewProjection,
                                    previousModel: matrix_identity_float4x4,
                                    targetSize: SIMD2(Float(targets.position.width), Float(targets.position.height)))
        encoder.setRenderPipelineState(gBufferPipeline)
        encoder.setDepthStencilState(depthState)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentTexture(environment.dfg, index: 0)
        for (i, item) in scene.items.enumerated() {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, material: item.material)
            motion.previousModel = request.previousTransforms[i]
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setVertexBytes(&motion, length: MemoryLayout<MotionUniforms>.stride, index: 3)
            encoder.setFragmentBytes(&motion, length: MemoryLayout<MotionUniforms>.stride, index: 3)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                                          indexBuffer: mesh.indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// The images for a target of this size, made on first use. Two sizes are kept, so two
    /// windows of different sizes (one renderer draws every window) don't remake about 1 GB of
    /// images a frame each (v1.1 code review); a new size replaces the one used least recently.
    private func targets(width: Int, height: Int) throws -> Targets {
        let size = SIMD2(width, height)
        targetSizes.removeAll { $0 == size }
        targetSizes.append(size)
        if let existing = targets[size] { return existing }
        while targetSizes.count > 2 { targets[targetSizes.removeFirst()] = nil }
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
        let surface: MTLTextureUsage = [.renderTarget, .shaderRead]
        let made = Targets(position: try make(Self.positionFormat, surface),
                           normal: try make(Self.surfaceFormat, surface),
                           specular: try make(Self.surfaceFormat, surface),
                           diffuse: try make(Self.surfaceFormat, surface),
                           motion: try make(TemporalDenoiser.motionFormat, surface),
                           roughness: try make(TemporalDenoiser.roughnessFormat, surface),
                           specularAlbedo: try make(Self.surfaceFormat, surface),
                           depths: try make(Self.depthsFormat, surface),
                           depth: try make(FrameRenderer.depthPixelFormat, surface),
                           light: try make(Self.lightFormat, [.shaderRead, .shaderWrite]),
                           liveLight: try make(Self.liveLightFormat, [.shaderRead, .shaderWrite]),
                           studioLight: try make(Self.liveLightFormat, [.shaderRead, .shaderWrite]))
        targets[size] = made
        return made
    }
}

/// Twin of `TraceUniforms` in RayTracing.metal.
struct TraceUniforms {
    var cameraPosition: SIMD3<Float>
    var environmentTurn: Float
    var lightTurn: Float
    var prefilteredLevels: Float
    var firstSample: UInt32
    var sampleCount: UInt32
    var totalSamples: UInt32
    var sequenceOffset: UInt32
    var fillsBackground: UInt32
    var writesStudioLight: UInt32
    var tracesReflections: UInt32
    var lampCount: UInt32
    var lampPower: Float
    var movingCount: UInt32
    var background: SIMD4<Float>
}

/// Twin of `MotionUniforms` in Motion.h.
struct MotionUniforms {
    var viewProjection: simd_float4x4
    var previousViewProjection: simd_float4x4
    var previousModel: simd_float4x4
    var targetSize: SIMD2<Float>
}

import Metal
import simd

/// Screen-space ambient occlusion for `Lighting.studioWithOcclusion` (step 7b-3): the studio light
/// darkened where the image shows a point enclosed by nearby parts, without ray tracing. The
/// scene's distances from the camera are drawn at half size, two compute passes estimate the
/// occlusion from them and blur it, and the studio-lit pass (`occludedPipeline`) applies it. How,
/// and where the technique comes from: AmbientOcclusion.metal.
final class ScreenSpaceOcclusion {
    /// How far a surface can occlude a point, in millimeters, and how strongly. Chosen by eye on
    /// the back at 2560 × 1600 against the ray-traced still, from 0.8 to 3 mm (step 7b-3): 0.8 only
    /// rimmed the sinks, 3 darkened broad patches of plate; 4 and 5 mm (2026-12-05, with this
    /// pattern) smudged the dial ring under the hands and mottled the plate under the balance. The
    /// strength makes the floor beside a wall go about as dark as ray-traced (`AmbientOcclusionTests`: 11% darker at 3, 4.5% at 1.5,
    /// 20% at 5, against 14% ray-traced).
    static let radius: Float = 2
    static let intensity: Float = 3
    /// Height above a surface's tangent plane that doesn't count, in millimeters: keeps a curved
    /// part's flat triangles from shading themselves.
    static let bias: Float = 0.01
    /// The spiral's radius in half-size pixels at most: up close the radius covers many pixels,
    /// and samples spread that far miss the GPU's caches; nearer occlusion is still found.
    static let largestPixelRadius: Float = 48

    let distancePipeline: MTLRenderPipelineState
    let occludedPipeline: MTLRenderPipelineState
    /// The same, also writing motion vectors, for temporal antialiasing (step 7d-1).
    let occludedMotionPipeline: MTLRenderPipelineState
    private let estimatePipeline: MTLComputePipelineState
    private let blurPipeline: MTLComputePipelineState
    private let device: MTLDevice
    /// The half-size images, by the full-size target's size: one set per window size in use, so
    /// two windows of different sizes don't remake them every frame. Emptied past a few sizes,
    /// as a window being resized leaves old ones behind.
    private var images: [SIMD2<Int>: Images] = [:]

    struct Images {
        let distance: MTLTexture
        let depth: MTLTexture
        /// (occlusion, distance): estimated into the first, blurred across into the second and
        /// back, so the first holds the result.
        let occlusion: [MTLTexture]
    }

    init(device: MTLDevice, library: MTLLibrary) throws {
        let distance = MTLRenderPipelineDescriptor()
        distance.vertexFunction = library.makeFunction(name: "meshVertex")
        distance.fragmentFunction = library.makeFunction(name: "meshDistanceFragment")
        distance.colorAttachments[0].pixelFormat = .r32Float
        distance.depthAttachmentPixelFormat = FrameRenderer.depthPixelFormat
        let occluded = MTLRenderPipelineDescriptor()
        occluded.vertexFunction = library.makeFunction(name: "meshVertex")
        occluded.fragmentFunction = try ShadowMaps.studioFunction("meshOccludedFragment", castShadows: false,
                                                                  library: library)
        occluded.colorAttachments[0].pixelFormat = FrameRenderer.scenePixelFormat
        occluded.depthAttachmentPixelFormat = FrameRenderer.depthPixelFormat
        let occludedMotion = MTLRenderPipelineDescriptor()
        occludedMotion.vertexFunction = library.makeFunction(name: "surfaceVertex")
        occludedMotion.fragmentFunction = try ShadowMaps.studioFunction("meshOccludedMotionFragment", castShadows: false,
                                                                        library: library)
        FrameRenderer.addMotionTargets(to: occludedMotion)
        guard let estimate = library.makeFunction(name: "estimateOcclusion"),
              let blur = library.makeFunction(name: "blurOcclusion") else {
            throw RendererError.setupFailed("ambient occlusion functions")
        }
        distancePipeline = try device.makeRenderPipelineState(descriptor: distance)
        occludedPipeline = try device.makeRenderPipelineState(descriptor: occluded)
        occludedMotionPipeline = try device.makeRenderPipelineState(descriptor: occludedMotion)
        estimatePipeline = try device.makeComputePipelineState(function: estimate)
        blurPipeline = try device.makeComputePipelineState(function: blur)
        self.device = device
    }

    /// The half-size pass that draws the scene's distances, for a target of this size.
    func distancePass(width: Int, height: Int) throws -> MTLRenderPassDescriptor {
        let images = try self.images(width: width, height: height)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = images.distance
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = images.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        return pass
    }

    /// Encodes the estimate and the blur from the distances drawn this frame for a target of this
    /// size; returns the occlusion for `occludedPipeline` to read.
    func encode(camera: Camera, aspectRatio: Float, width: Int, height: Int,
                commandBuffer: MTLCommandBuffer, timing: PassTimestamps? = nil) throws -> MTLTexture {
        guard let images = images[SIMD2(width, height)],
              let encoder = commandBuffer.makeComputeCommandEncoder(.occlusion, timing: timing) else {
            throw RendererError.setupFailed("ambient occlusion encoder")
        }
        let forward = simd_normalize(camera.target - camera.position)
        let right = simd_normalize(simd_cross(forward, camera.up))
        var uniforms = OcclusionUniforms(
            cameraPosition: camera.position, forward: forward, right: right, up: simd_cross(right, forward),
            tanHalfFieldOfView: tan(camera.fieldOfView / 2), aspectRatio: aspectRatio,
            radius: Self.radius, bias: Self.bias, intensity: Self.intensity,
            largestPixelRadius: Self.largestPixelRadius)
        let size = MTLSize(width: images.distance.width, height: images.distance.height, depth: 1)
        func dispatch(_ pipeline: MTLComputePipelineState) {
            encoder.setComputePipelineState(pipeline)
            encoder.dispatchThreadgroups(MTLSize(width: (size.width + 7) / 8, height: (size.height + 7) / 8, depth: 1),
                                         threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        }
        encoder.setTexture(images.distance, index: 0)
        encoder.setTexture(images.occlusion[0], index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<OcclusionUniforms>.stride, index: 0)
        dispatch(estimatePipeline)
        for (from, to, step) in [(0, 1, SIMD2<Int32>(1, 0)), (1, 0, SIMD2<Int32>(0, 1))] {
            var step = step
            encoder.setTexture(images.occlusion[from], index: 0)
            encoder.setTexture(images.occlusion[to], index: 1)
            encoder.setBytes(&step, length: MemoryLayout<SIMD2<Int32>>.stride, index: 0)
            dispatch(blurPipeline)
        }
        encoder.endEncoding()
        return images.occlusion[0]
    }

    private func images(width: Int, height: Int) throws -> Images {
        let key = SIMD2(width, height)
        if let images = images[key] { return images }
        if images.count >= 4 { images.removeAll() }
        let halfWidth = max((width + 1) / 2, 1), halfHeight = max((height + 1) / 2, 1)
        func make(_ format: MTLPixelFormat, usage: MTLTextureUsage,
                  storage: MTLStorageMode = .private) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: halfWidth,
                                                                      height: halfHeight, mipmapped: false)
            descriptor.usage = usage
            descriptor.storageMode = storage
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError.setupFailed("ambient occlusion texture")
            }
            return texture
        }
        let made = Images(
            distance: try make(.r32Float, usage: [.renderTarget, .shaderRead]),
            depth: try make(FrameRenderer.depthPixelFormat, usage: .renderTarget, storage: .memoryless),
            // Half floats: the blur and the upsampling only compare distances within 2%.
            occlusion: try (0..<2).map { _ in try make(.rg16Float, usage: [.shaderRead, .shaderWrite]) })
        images[key] = made
        return made
    }
}

/// Twin of OcclusionUniforms in AmbientOcclusion.metal; field order and types must match.
struct OcclusionUniforms {
    var cameraPosition: SIMD3<Float>
    var forward: SIMD3<Float>
    var right: SIMD3<Float>
    var up: SIMD3<Float>
    var tanHalfFieldOfView: Float
    var aspectRatio: Float
    var radius: Float
    var bias: Float
    var intensity: Float
    var largestPixelRadius: Float
}

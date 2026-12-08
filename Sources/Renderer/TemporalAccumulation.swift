import Metal

/// One window's running mean of ray-traced light (Accumulation.metal says how), for one target
/// size: two sets of history images, read and written in turn each frame, and the frame's light
/// for the tone-mapping pass (step 7b-2). 50 bytes a pixel in all, 18 more since the means went
/// to 32 bits and each pixel got an age (step 14b-2): about 180 MB more for a 4080 × 2422 window.
final class TemporalAccumulation {
    let width: Int
    let height: Int
    /// The mean difference from the studio-only light (rgb) and how many frames it holds (alpha).
    /// 32-bit floats: past a few hundred frames, a half float's mean no longer moves by a
    /// frame's 1/n share (step 14b-2).
    private let differences: [MTLTexture]
    /// Frames since each pixel's light could last have changed, as n / 255 (Accumulation.metal).
    private let ages: [MTLTexture]
    /// The view depth each history pixel was for; 0 where nothing covered it.
    private let depths: [MTLTexture]
    /// This frame's light: the studio-only light plus the mean difference.
    let light: MTLTexture
    /// Which of the two sets holds the last frame.
    private var current = 0

    /// Frames in the running mean at most: a first guess, not tuned. More is smoother but lags
    /// more; after 32 frames a still shadow is a mean of 3.0 levels from a 1024-sample still
    /// (`LiveRayTracingTests`).
    static let maxFrames: Float = 32
    /// Frames in the running mean at most where the light can't be changing: still parts, a
    /// still camera (step 14b-2). About 8.5 s at 120 fps; grain falls as one over the square
    /// root of the frames, so to under a fifth of the 32-frame mean's.
    static let longFrames: Float = 1024
    /// Frames without a moving part in a pixel's paths, a camera move or a material change, before its mean runs
    /// long: by then the 32-frame mean holds 2% of what was there before ((31/32)^128).
    static let settleFrames: Float = 128
    /// Depths within 0.2% count as the same surface: 0.16 mm at the window's starting distance
    /// of 80 mm, under the gap between a wheel and the plate below it, yet more than a sloping
    /// face's depth changes between neighboring pixels there (about 0.02 mm a pixel, a few times
    /// that at a grazing angle). A guess to be checked on the running window.
    static let depthTolerance: Float = 0.002

    init(width: Int, height: Int, device: MTLDevice) throws {
        func make(_ format: MTLPixelFormat) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                      height: height, mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError.setupFailed("accumulation texture")
            }
            return texture
        }
        self.width = width
        self.height = height
        differences = [try make(.rgba32Float), try make(.rgba32Float)]
        depths = [try make(.r32Float), try make(.r32Float)]
        ages = [try make(.r8Unorm), try make(.r8Unorm)]
        light = try make(.rgba16Float)
    }

    /// Encodes this frame's accumulation from the traced `targets` into `light`. With
    /// `background`, uncovered pixels get that light (for MetalFX's scaler) instead of alpha 0.
    /// `sceneChanged`: the view or a material changed since last frame, so no pixel may average long; without
    /// `averagesLong`, none ever does (`FrameHistory.averagesLong`).
    func encode(_ targets: RayTracedLighting.Targets, reset: Bool, sceneChanged: Bool, averagesLong: Bool = true,
                background: SIMD4<Float>? = nil,
                pipeline: MTLComputePipelineState,
                into commandBuffer: MTLCommandBuffer, timing: PassTimestamps? = nil) throws {
        guard let encoder = commandBuffer.makeComputeCommandEncoder(.accumulation, timing: timing) else {
            throw RendererError.setupFailed("accumulation encoder")
        }
        let next = 1 - current
        var uniforms = AccumulationUniforms(reset: reset ? 1 : 0, maxFrames: Self.maxFrames,
                                            depthTolerance: Self.depthTolerance,
                                            fillsBackground: background == nil ? 0 : 1,
                                            sceneChanged: sceneChanged ? 1 : 0, longFrames: averagesLong ? Self.longFrames : Self.maxFrames,
                                            settleFrames: Self.settleFrames, background: background ?? .zero)
        encoder.setComputePipelineState(pipeline)
        for (i, texture) in [targets.liveLight, targets.studioLight, targets.motion, targets.depths,
                             differences[current], depths[current], differences[next], depths[next],
                             light, targets.normal, ages[current], ages[next]].enumerated() {
            encoder.setTexture(texture, index: i)
        }
        encoder.setBytes(&uniforms, length: MemoryLayout<AccumulationUniforms>.stride, index: 0)
        encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        current = next
    }
}

/// Twin of `AccumulationUniforms` in Accumulation.metal.
struct AccumulationUniforms {
    var reset: UInt32
    var maxFrames: Float
    var depthTolerance: Float
    var fillsBackground: UInt32 = 0
    var sceneChanged: UInt32 = 0
    var longFrames: Float = 32
    var settleFrames: Float = 128
    var background: SIMD4<Float> = .zero
}

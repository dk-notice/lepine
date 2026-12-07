import Metal

/// One window's temporal antialiasing (Antialiasing.metal says how), for one target size: two
/// history images, read and written in turn each frame, the frame's result for the tone-mapping
/// pass, and the motion vectors and depths a studio-lit frame draws for it (a ray-traced frame
/// brings its own) (step 7d-1).
final class TemporalAntialiasing {
    let width: Int
    let height: Int
    /// The picture so far, as compressed light (`compress` in Antialiasing.metal).
    private let histories: [MTLTexture]
    /// This frame's result: light, the background blended into the edges.
    let output: MTLTexture
    /// Drawn by the studio-lit passes beside their light (`meshMotionFragment`).
    let motion: MTLTexture
    let depths: MTLTexture
    /// Which history holds the last frame.
    private var current = 0

    /// This frame's share of the result: about the last ten frames count, so a still picture is
    /// averaged over ten points of the jitter pattern, and a change shows within a few frames.
    /// Karis (2014) and most engines use 0.05 to 0.1; the larger keeps a moving part sharper.
    static let currentWeight: Float = 0.1
    /// The box the history is clipped to, in standard deviations of the neighbors' colors around
    /// their mean: Salvi (2016) suggests 1 to 1.25; wider lets more history through (smoother,
    /// but trails behind moving parts).
    static let clipWidth: Float = 1

    init(width: Int, height: Int, device: MTLDevice) throws {
        func make(_ format: MTLPixelFormat, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                      height: height, mipmapped: false)
            descriptor.usage = usage
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError.setupFailed("antialiasing texture")
            }
            return texture
        }
        self.width = width
        self.height = height
        histories = [try make(.rgba16Float, [.shaderRead, .shaderWrite]),
                     try make(.rgba16Float, [.shaderRead, .shaderWrite])]
        output = try make(.rgba16Float, [.shaderRead, .shaderWrite])
        motion = try make(TemporalDenoiser.motionFormat, [.renderTarget, .shaderRead])
        depths = try make(RayTracedLighting.depthsFormat, [.renderTarget, .shaderRead])
    }

    /// Encodes this frame's resolve of `light` (alpha 0 where nothing is drawn) into `output`,
    /// following `motion` and picking each pixel's nearest neighbor by `depths` (view depth in x,
    /// 0 where nothing is drawn).
    func encode(light: MTLTexture, motion: MTLTexture, depths: MTLTexture, reset: Bool,
                pipeline: MTLComputePipelineState, into commandBuffer: MTLCommandBuffer,
                timing: PassTimestamps? = nil) throws {
        guard let encoder = commandBuffer.makeComputeCommandEncoder(.antialiasing, timing: timing) else {
            throw RendererError.setupFailed("antialiasing encoder")
        }
        let next = 1 - current
        var uniforms = AntialiasingUniforms(reset: reset ? 1 : 0, currentWeight: Self.currentWeight,
                                            clipWidth: Self.clipWidth, background: FrameRenderer.backgroundLight)
        encoder.setComputePipelineState(pipeline)
        for (i, texture) in [light, motion, depths, histories[current], histories[next], output].enumerated() {
            encoder.setTexture(texture, index: i)
        }
        encoder.setBytes(&uniforms, length: MemoryLayout<AntialiasingUniforms>.stride, index: 0)
        encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        current = next
    }
}

/// Twin of `AntialiasingUniforms` in Antialiasing.metal.
struct AntialiasingUniforms {
    var reset: UInt32
    var currentWeight: Float
    var clipWidth: Float
    var background: SIMD4<Float>
}

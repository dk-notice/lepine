import Metal
import MetalFX
import simd

/// MetalFX's temporal scaler (`MTLFXTemporalScaler`) for one pair of sizes: it enlarges a
/// ray-traced window frame traced smaller than the window (step 14a, dynamic resolution) to the
/// window's size, using the camera's jitter and the motion vectors to rebuild detail from earlier
/// frames. In scaled frames it takes the place of the temporal antialiasing, whose job it also does.
///
/// It is not MetalFX's denoiser (`TemporalDenoiser`): it doesn't remove grain, so it enlarges the
/// accumulation's already clean light. Timed with blank inputs on an M4 Max at 4112 × 2580: 1.67 ms
/// from 83% of the size, 1.32 from 67%, 1.03 from 50%, about what the antialiasing it replaces
/// takes (1.1 to 1.4 ms) (one-off, step 14a). The denoiser's enlarging took 4 to 8 ms (step 7b-2).
///
/// Sendable only so it can be made on another thread (`FrameHistory.makesScalersInBackground`):
/// it is handed over whole and then used by one window's frames alone.
final class TemporalScaler: @unchecked Sendable {
    let inputWidth: Int
    let inputHeight: Int
    let outputWidth: Int
    let outputHeight: Int
    private let scaler: MTLFXTemporalScaler
    /// The enlarged frame, read by depth of field and the tone-mapping pass.
    let output: MTLTexture
    /// No frame enlarged yet: the first must start a history of its own.
    private var isFresh = true

    /// The largest enlargement MetalFX offers on Apple silicon (3× on an M4 Max).
    static let largestScale: Float = 3

    init(inputWidth: Int, inputHeight: Int, outputWidth: Int, outputHeight: Int, device: MTLDevice) throws {
        guard MTLFXTemporalScalerDescriptor.supportsDevice(device) else {
            throw RendererError.setupFailed("MetalFX temporal scaler (not supported on this GPU)")
        }
        let descriptor = MTLFXTemporalScalerDescriptor()
        descriptor.colorTextureFormat = TemporalDenoiser.colorFormat
        descriptor.depthTextureFormat = FrameRenderer.depthPixelFormat
        descriptor.motionTextureFormat = TemporalDenoiser.motionFormat
        descriptor.outputTextureFormat = TemporalDenoiser.colorFormat
        descriptor.inputWidth = inputWidth
        descriptor.inputHeight = inputHeight
        descriptor.outputWidth = outputWidth
        descriptor.outputHeight = outputHeight
        // Compile now, not over the first frames, as the denoiser does.
        descriptor.requiresSynchronousInitialization = true
        guard let scaler = descriptor.makeTemporalScaler(device: device) else {
            throw RendererError.setupFailed("MetalFX temporal scaler")
        }
        let outputDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: TemporalDenoiser.colorFormat, width: outputWidth, height: outputHeight, mipmapped: false)
        outputDescriptor.usage = scaler.outputTextureUsage.union(.shaderRead)
        outputDescriptor.storageMode = .private
        guard let output = device.makeTexture(descriptor: outputDescriptor) else {
            throw RendererError.setupFailed("scaler output texture")
        }
        self.inputWidth = inputWidth
        self.inputHeight = inputHeight
        self.outputWidth = outputWidth
        self.outputHeight = outputHeight
        self.scaler = scaler
        self.output = output
    }

    func fits(input: SIMD2<Int>, output: SIMD2<Int>) -> Bool {
        SIMD2(inputWidth, inputHeight) == input && SIMD2(outputWidth, outputHeight) == output
    }

    /// Encodes the enlarging of `light` (input-sized, carrying its own background) into `output`,
    /// with the frame's depth and motion vectors (in input pixels) from `targets`. `jitter` is
    /// the camera's offset this frame in input pixels.
    func encode(light: MTLTexture, targets: RayTracedLighting.Targets, jitter: SIMD2<Float>, resetHistory: Bool,
                into commandBuffer: MTLCommandBuffer) {
        scaler.colorTexture = light
        scaler.depthTexture = targets.depth
        scaler.motionTexture = targets.motion
        scaler.outputTexture = output
        scaler.jitterOffsetX = TemporalDenoiser.jitterSign * jitter.x
        scaler.jitterOffsetY = TemporalDenoiser.jitterSign * jitter.y
        scaler.motionVectorScaleX = 1  // motion is written in (input) pixels
        scaler.motionVectorScaleY = 1
        scaler.isDepthReversed = false  // Lepine's depth runs from 0 (near) to 1 (far)
        scaler.reset = resetHistory || isFresh
        isFresh = false
        scaler.encode(commandBuffer: commandBuffer)
    }
}

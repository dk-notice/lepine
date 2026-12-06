import Metal
import MetalFX
import simd

/// MetalFX's temporal denoiser (`MTLFXTemporalDenoisedScaler`, macOS 26 or later) for one
/// target size, at full resolution: it takes a grainy ray-traced frame with its surface images
/// and motion vectors and returns a clean one, using what it kept of earlier frames (step 7b-2).
/// It can also enlarge a smaller input (up to 3× on an M4 Max); Lepine traces every pixel, so
/// input and output sizes are the same (owner, 2026-12-05: full resolution first, then decide).
final class TemporalDenoiser {
    let width: Int
    let height: Int
    private let scaler: MTLFXTemporalDenoisedScaler
    /// The clean frame, read by the tone-mapping pass.
    let output: MTLTexture
    /// No frame denoised yet: the first must start a history of its own.
    private var isFresh = true

    static let colorFormat = MTLPixelFormat.rgba16Float
    static let motionFormat = MTLPixelFormat.rg16Float
    static let roughnessFormat = MTLPixelFormat.r16Float

    init(width: Int, height: Int, device: MTLDevice) throws {
        guard MTLFXTemporalDenoisedScalerDescriptor.supportsDevice(device) else {
            throw RendererError.setupFailed("MetalFX denoiser (not supported on this GPU)")
        }
        let descriptor = MTLFXTemporalDenoisedScalerDescriptor()
        descriptor.colorTextureFormat = Self.colorFormat
        descriptor.depthTextureFormat = FrameRenderer.depthPixelFormat
        descriptor.motionTextureFormat = Self.motionFormat
        descriptor.diffuseAlbedoTextureFormat = RayTracedLighting.surfaceFormat
        descriptor.specularAlbedoTextureFormat = RayTracedLighting.surfaceFormat
        descriptor.normalTextureFormat = RayTracedLighting.surfaceFormat
        descriptor.roughnessTextureFormat = Self.roughnessFormat
        descriptor.outputTextureFormat = Self.colorFormat
        descriptor.inputWidth = width
        descriptor.inputHeight = height
        descriptor.outputWidth = width
        descriptor.outputHeight = height
        // Compile now, not over the first frames: otherwise MetalFX passes frames through
        // untouched until it is ready, and the first denoised images would be grainy.
        descriptor.requiresSynchronousInitialization = true
        guard let scaler = descriptor.makeTemporalDenoisedScaler(device: device) else {
            throw RendererError.setupFailed("MetalFX denoiser")
        }
        let outputDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.colorFormat, width: width, height: height, mipmapped: false)
        outputDescriptor.usage = scaler.outputTextureUsage.union(.shaderRead)
        outputDescriptor.storageMode = .private
        guard let output = device.makeTexture(descriptor: outputDescriptor) else {
            throw RendererError.setupFailed("denoiser output texture")
        }
        self.width = width
        self.height = height
        self.scaler = scaler
        self.output = output
    }

    /// Encodes the denoising of `targets.liveLight` into `output`. `jitter` is the camera's
    /// offset this frame in pixels; `view` and `projection` are unjittered.
    func encode(_ targets: RayTracedLighting.Targets, jitter: SIMD2<Float>, view: simd_float4x4,
                projection: simd_float4x4, resetHistory: Bool, into commandBuffer: MTLCommandBuffer) {
        scaler.colorTexture = targets.liveLight
        scaler.depthTexture = targets.depth
        scaler.motionTexture = targets.motion
        scaler.diffuseAlbedoTexture = targets.diffuse
        scaler.specularAlbedoTexture = targets.specularAlbedo
        scaler.normalTexture = targets.normal
        scaler.roughnessTexture = targets.roughness
        scaler.outputTexture = output
        scaler.jitterOffsetX = Self.jitterSign * jitter.x
        scaler.jitterOffsetY = Self.jitterSign * jitter.y
        scaler.motionVectorScaleX = 1  // motion is written in pixels
        scaler.motionVectorScaleY = 1
        scaler.isDepthReversed = false  // Lepine's depth runs from 0 (near) to 1 (far)
        scaler.worldToViewMatrix = view
        scaler.viewToClipMatrix = projection
        scaler.shouldResetHistory = resetHistory || isFresh
        isFresh = false
        scaler.encode(commandBuffer: commandBuffer)
    }

    /// How the camera's jitter is reported to MetalFX, relative to how it is applied (see
    /// `FrameRenderer.jittered`): as applied, in pixels, which is how the header describes it.
    /// The other sign was tried on a still block's edges and couldn't be told apart (mean edge
    /// error 24.1 against 24.8 levels, no jitter 23.6), so this is unconfirmed (step 7b-2).
    static let jitterSign: Float = 1
}

import Metal
import simd

/// What one window's previous frame drew, for `Lighting.live` (step 7b-2): each item's transform
/// and the camera, so every pixel's motion since then can be worked out; the frame count, which
/// picks each frame's new rays and camera jitter; and the window's accumulation and MetalFX
/// denoiser, which keep their own history of earlier frames. One per window: two windows sharing one would see each other's
/// frames as their past.
///
/// Items are matched to the previous frame's by their place in the list. The app builds the
/// list in the same order every frame; when its length changes (a dial or the frame switched
/// on or off) the history starts again.
public final class FrameHistory {
    /// Frames drawn since the history last started; picks the rays and the jitter.
    private(set) var frameIndex: UInt32 = 0
    private var previous: (viewProjection: simd_float4x4, transforms: [simd_float4x4], size: SIMD2<Int>,
                           denoiser: LiveDenoiser)?
    private var metalFX: TemporalDenoiser?
    private var accumulation: TemporalAccumulation?

    public init() {}

    /// Last frame's camera and transforms for a frame of this size, item count and denoiser, or
    /// nil if there is no usable previous frame (the first, after a change of size, items or
    /// denoiser, whose history holds something else, or after a frame lit some other way).
    func previousFrame(size: SIMD2<Int>, itemCount: Int,
                       denoiser: LiveDenoiser) -> (viewProjection: simd_float4x4, transforms: [simd_float4x4])? {
        guard let previous, previous.size == size, previous.transforms.count == itemCount,
              previous.denoiser == denoiser else { return nil }
        return (previous.viewProjection, previous.transforms)
    }

    /// Remembers the frame just encoded.
    func record(viewProjection: simd_float4x4, transforms: [simd_float4x4], size: SIMD2<Int>,
                denoiser: LiveDenoiser) {
        previous = (viewProjection, transforms, size, denoiser)
        frameIndex &+= 1
    }

    /// Forgets the past: the next live frame starts afresh (a frame was lit another way).
    func forget() {
        previous = nil
    }

    /// The MetalFX denoiser for this size, made (with a fresh history) when the size changes.
    func metalFX(width: Int, height: Int, device: MTLDevice) throws -> TemporalDenoiser {
        if let metalFX, metalFX.width == width, metalFX.height == height { return metalFX }
        let made = try TemporalDenoiser(width: width, height: height, device: device)
        metalFX = made
        return made
    }

    /// The accumulation images for this size, made when the size changes (a size change also
    /// means no previous frame, so they start afresh).
    func accumulation(width: Int, height: Int, device: MTLDevice) throws -> TemporalAccumulation {
        if let accumulation, accumulation.width == width, accumulation.height == height { return accumulation }
        let made = try TemporalAccumulation(width: width, height: height, device: device)
        accumulation = made
        return made
    }

    /// This frame's camera jitter in pixels, each axis within ±0.5: the Halton sequence in bases
    /// 2 and 3, as MetalFX's documentation suggests, so over a few frames the samples cover each
    /// pixel evenly. Cycles every `jitterCycle` frames.
    var jitter: SIMD2<Float> {
        let i = Int(frameIndex % Self.jitterCycle) + 1  // Halton's first point (index 0) is 0
        return SIMD2(Self.halton(i, base: 2), Self.halton(i, base: 3)) - 0.5
    }

    static let jitterCycle: UInt32 = 32

    static func halton(_ index: Int, base: Int) -> Float {
        var result: Float = 0, fraction: Float = 1, i = index
        while i > 0 {
            fraction /= Float(base)
            result += fraction * Float(i % base)
            i /= base
        }
        return result
    }
}

import Metal
import simd

/// What one window's previous frame drew, for `Lighting.live` (step 7b-2) and temporal
/// antialiasing in any lighting (step 7d-1): each item's transform and the camera, so every
/// pixel's motion since then can be worked out; the frame count, which picks each frame's new rays
/// and camera jitter; and the window's accumulation, MetalFX denoiser and antialiasing, which keep
/// their own history of earlier frames. One per window: two windows sharing one would see each
/// other's frames as their past.
///
/// Items are matched to the previous frame's by their place in the list. The app builds the
/// list in the same order every frame; when the meshes in it change (a dial or the frame
/// switched on or off, or one part swapped for another at the same place) the history starts
/// again, rather than take one part's last position for another's.
public final class FrameHistory {
    /// Window frames drawn with this history (never reset: it only picks the rays and the jitter).
    private(set) var frameIndex: UInt32 = 0
    private var previous: (viewProjection: simd_float4x4, transforms: [simd_float4x4], meshes: [MeshHandle],
                           size: SIMD2<Int>,
                           lighting: Lighting, antialiased: Bool)?
    private var metalFX: TemporalDenoiser?
    /// A size MetalFX's denoiser doesn't have yet, and the frames drawn at it so far.
    private var pendingSize: (size: SIMD2<Int>, frames: Int)?
    private var accumulation: TemporalAccumulation?
    private var antialiasing: TemporalAntialiasing?

    public init() {}

    /// Last frame's camera and transforms for a frame of this size, list of meshes, lighting and
    /// antialiasing, or nil if there is no usable previous frame (the first, after a change of
    /// any of them, whose histories hold something else, or after a still).
    func previousFrame(size: SIMD2<Int>, meshes: [MeshHandle], lighting: Lighting,
                       antialiased: Bool) -> (viewProjection: simd_float4x4, transforms: [simd_float4x4])? {
        guard let previous, previous.size == size, previous.meshes == meshes,
              previous.lighting == lighting, previous.antialiased == antialiased else { return nil }
        return (previous.viewProjection, previous.transforms)
    }

    /// Remembers the frame just encoded.
    func record(viewProjection: simd_float4x4, transforms: [simd_float4x4], meshes: [MeshHandle],
                size: SIMD2<Int>, lighting: Lighting, antialiased: Bool) {
        previous = (viewProjection, transforms, meshes, size, lighting, antialiased)
        frameIndex &+= 1
    }

    /// Forgets the past: the next window frame starts afresh (a still was drawn with it).
    func forget() {
        previous = nil
    }

    /// The MetalFX denoiser for this size, or nil while the window is being resized. Making one
    /// takes 120 to 340 ms on an M4 Max (2560 × 1600 to 4080 × 2422, one-off, step 7b-2), so
    /// after a size change it is made only once the size has held for `settleFrames`; until
    /// then the frames are shown undenoised. The first one is made at once.
    func metalFX(width: Int, height: Int, device: MTLDevice) throws -> TemporalDenoiser? {
        let size = SIMD2(width, height)
        if let metalFX, metalFX.width == width, metalFX.height == height { return metalFX }
        if metalFX != nil {
            let frames = pendingSize?.size == size ? pendingSize!.frames + 1 : 1
            pendingSize = (size, frames)
            guard frames >= Self.settleFrames else { return nil }
        }
        pendingSize = nil
        let made = try TemporalDenoiser(width: width, height: height, device: device)
        metalFX = made
        return made
    }

    /// An eighth of a second at 120 Hz.
    static let settleFrames = 15

    /// The accumulation images for this size, made when the size changes (a size change also
    /// means no previous frame, so they start afresh).
    func accumulation(width: Int, height: Int, device: MTLDevice) throws -> TemporalAccumulation {
        if let accumulation, accumulation.width == width, accumulation.height == height { return accumulation }
        let made = try TemporalAccumulation(width: width, height: height, device: device)
        accumulation = made
        return made
    }

    /// The antialiasing images for this size, made when the size changes, as the accumulation's.
    func antialiasing(width: Int, height: Int, device: MTLDevice) throws -> TemporalAntialiasing {
        if let antialiasing, antialiasing.width == width, antialiasing.height == height { return antialiasing }
        let made = try TemporalAntialiasing(width: width, height: height, device: device)
        antialiasing = made
        return made
    }

    /// This frame's camera jitter in pixels, each axis within ±0.5: the Halton sequence in bases
    /// 2 and 3, as MetalFX's documentation suggests, so over a few frames the samples cover each
    /// pixel evenly. Cycles every `jitterCycle` frames. For MetalFX and temporal antialiasing.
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

import Foundation
import Metal
import simd
import Synchronization

/// What one window's previous frame drew, for `Lighting.live` (step 7b-2) and temporal
/// antialiasing in any lighting (step 7d-1): each item's transform and the camera, so every
/// pixel's motion since then can be worked out; the frame count, which picks each frame's new rays
/// and camera jitter; and the window's accumulation, MetalFX denoiser and antialiasing, which keep
/// their own history of earlier frames. One per window: two windows sharing one would see each
/// other's frames as their past.
///
/// Items are matched to the previous frame's by their place in the list, and only while the
/// list's identities (`DrawItem.identity`) are last frame's in the same order: when a part comes
/// or goes (a dial or the frame switched on or off) or the list is reordered, the history starts
/// again (step 12-1; before, only a change of length did).
public final class FrameHistory {
    /// Window frames drawn with this history (never reset: it only picks the rays and the jitter).
    private(set) var frameIndex: UInt32 = 0
    /// Ray-traced paths a pixel traced with this history so far: each live frame's paths are
    /// numbered on from the last frame's, so a frame never repeats an earlier one's random rays
    /// when the count changes from frame to frame (step 12b).
    private var pathsTraced: UInt32 = 0
    private var previous: (viewProjection: simd_float4x4, transforms: [simd_float4x4], meshes: [Int], materials: [Material],
                           lightTurn: Float, identities: [Int],
                           size: SIMD2<Int>, lighting: Lighting, antialiased: Bool, effects: LightingEffects)?
    private var metalFX: TemporalDenoiser?
    /// A size MetalFX's denoiser doesn't have yet, and the frames drawn at it so far.
    private var pendingSize: (size: SIMD2<Int>, frames: Int)?
    private var accumulation: TemporalAccumulation?
    private var antialiasing: TemporalAntialiasing?
    private var scaler: TemporalScaler?
    /// A scaler being made in the background (`makesScalersInBackground`).
    private let scalerMaking = ScalerMaking()
    /// Whether a new MetalFX scaler is made off the frame, the frames meanwhile drawn at the size
    /// the last one takes (or at full size): a window's, where making one stalls the picture
    /// (145 ms on an M4 Max, over a second the first time; step 14a). Off, as for offscreen
    /// renders and tests, it is made at once and the frame waits.
    public var makesScalersInBackground = false
    /// Whether still pixels may average past 32 frames (step 14b-2); off, the accumulation
    /// behaves as before that step, for comparing the two in tests.
    var averagesLong = true

    public init() {}

    /// Last frame's camera and transforms for a frame of this size, item identities, lighting,
    /// antialiasing and ray-traced effects, or nil if there is no usable previous frame (the first, after a change of
    /// any of them, whose histories hold something else, or after a still).
    func previousFrame(size: SIMD2<Int>, identities: [Int], lighting: Lighting, antialiased: Bool,
                       effects: LightingEffects = .all) -> (viewProjection: simd_float4x4, transforms: [simd_float4x4],
                                                            meshes: [Int], materials: [Material], lightTurn: Float)? {
        guard let previous, previous.size == size, previous.identities == identities,
              previous.lighting == lighting, previous.antialiased == antialiased,
              previous.effects == effects else { return nil }
        return (previous.viewProjection, previous.transforms, previous.meshes, previous.materials, previous.lightTurn)
    }

    /// Remembers the frame just encoded.
    /// `meshes` are the items' mesh indices (`MeshHandle.index`), so a part that swaps shapes in
    /// place (the hairspring) counts as moving (`SweptCylinder`); `materials`, so a change of finish
    /// keeps the accumulation's history short (step 14b-2), and `lightTurn`, so a moving light does
    /// (step 15).
    func record(viewProjection: simd_float4x4, transforms: [simd_float4x4], meshes: [Int], materials: [Material],
                lightTurn: Float, identities: [Int], size: SIMD2<Int>, lighting: Lighting, antialiased: Bool,
                effects: LightingEffects = .all) {
        previous = (viewProjection, transforms, meshes, materials, lightTurn, identities, size, lighting, antialiased,
                    effects)
        frameIndex &+= 1
    }

    /// The number of a live frame's first path, for `samples` paths a pixel; the next frame's
    /// numbers follow on.
    func nextSequenceOffset(samples: Int) -> Int {
        defer { pathsTraced &+= UInt32(samples) }
        return Int(pathsTraced)
    }

    /// Forgets the past: the next window frame starts afresh (a still was drawn with it).
    func forget() {
        previous = nil
    }

    /// Set by the GPU's completion handler, on Metal's thread, when one of this history's frames
    /// failed (a hang stopped by the system's watchdog).
    let gpuFailure = FailedFrameFlag()

    /// After a frame failed on the GPU, drops MetalFX's scaler and denoiser and forgets the past,
    /// so the next frame starts with fresh ones. Why: on 2026-12-07 the window aborted inside
    /// MetalFX's scaler, in its Neural Engine step ("ANE inference operation failed", an
    /// assertion in Apple's MPSGraph, not an error Lepine can catch), right after a failed frame;
    /// the scaler kept the failed frame's history. Called before each live frame is encoded.
    func startAfreshIfAFrameFailed() {
        guard gpuFailure.take() else { return }
        previous = nil
        scaler = nil
        metalFX = nil
        pendingSize = nil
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

    /// MetalFX's scaler from this traced size to this window size (step 14a), made when either
    /// changes. A change of the traced size also means no previous frame, so it starts afresh.
    /// Made in the background with `makesScalersInBackground`: until it is ready, the last scaler
    /// if it enlarges to this window size (the frame is then traced at its size), else nil (the
    /// frame is drawn at full size); a scaler that can't be made gives nil for its sizes, without
    /// trying again each frame.
    func scaler(input: SIMD2<Int>, output: SIMD2<Int>, device: MTLDevice) throws -> TemporalScaler? {
        if let scaler, scaler.fits(input: input, output: output) { return scaler }
        guard makesScalersInBackground else {
            let made = try TemporalScaler(inputWidth: input.x, inputHeight: input.y,
                                          outputWidth: output.x, outputHeight: output.y, device: device)
            scaler = made
            return made
        }
        if let made = scalerMaking.made(input: input, output: output, device: device) {
            scaler = made
            return made
        }
        if let scaler, SIMD2(scaler.outputWidth, scaler.outputHeight) == output { return scaler }
        return nil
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

/// Whether a window frame failed on the GPU since `FrameHistory` last looked: set on Metal's
/// thread, taken on the frame's.
final class FailedFrameFlag: Sendable {
    private let failed = Atomic<Bool>(false)

    func record() { failed.store(true, ordering: .relaxed) }

    /// Whether one failed, clearing it.
    func take() -> Bool { failed.exchange(false, ordering: .relaxed) }
}

/// One MetalFX scaler being made on another thread for `FrameHistory`: what is asked for, and
/// what came of it.
private final class ScalerMaking: Sendable {
    private struct State {
        var sizes: (input: SIMD2<Int>, output: SIMD2<Int>)?
        /// Nil until made, and for good if it couldn't be: those sizes are then drawn at full size.
        var made: TemporalScaler?
    }
    private let state = Mutex(State())

    /// The scaler for these sizes if it has been made; otherwise nil, and it is started (once).
    /// A request for other sizes replaces the one before (its scaler, when made, is dropped).
    func made(input: SIMD2<Int>, output: SIMD2<Int>, device: MTLDevice) -> TemporalScaler? {
        let start: Bool = state.withLock { state in
            if let sizes = state.sizes, sizes.input == input, sizes.output == output {
                return false
            }
            state = State(sizes: (input, output))
            return true
        }
        if start {
            nonisolated(unsafe) let device = device
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                let made = try? TemporalScaler(inputWidth: input.x, inputHeight: input.y,
                                               outputWidth: output.x, outputHeight: output.y, device: device)
                state.withLock { state in
                    guard let sizes = state.sizes, sizes.input == input, sizes.output == output else { return }
                    state.made = made
                }
            }
            return nil
        }
        return state.withLock { state in
            guard let made = state.made else { return nil }
            state = State()  // handed over: the history holds it now
            return made
        }
    }
}

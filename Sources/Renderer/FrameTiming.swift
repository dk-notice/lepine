import Foundation

/// How long the GPU spent on one window frame: in all (`gpuTime`) and on each named pass; and
/// whether it went wrong (step 12-3).
public struct FrameTiming: Sendable, Equatable {
    /// Each command buffer's start to end, added up (`FrameRenderer.gpuTime(of:)`), in seconds.
    public var gpuTime: Double
    /// Each pass's own time, from the GPU's timestamp counters, in seconds; a pass run more than
    /// once in the frame is added up. Empty when the counters weren't sampled. MetalFX's denoiser
    /// encodes its own work and isn't timed: it shows only in `gpuTime`.
    public var passes: [GPUPass: Double]
    /// Whether any of the frame's command buffers failed on the GPU (a hang stopped by the
    /// system's watchdog, say): the frame wasn't shown, and its times may be cut short.
    public var failed: Bool
    /// What failed, for the log: the kind and the passes it reached (`GPUFailure`); nil when
    /// nothing did.
    public var failure: String?
    /// Ray-traced paths dropped because they came out infinite or not-a-number, or would have
    /// traced a ray that isn't traceable (`traceStudioLight`); 0 for a frame that traces none.
    public var badPaths: Int

    public init(gpuTime: Double, passes: [GPUPass: Double] = [:], failed: Bool = false, failure: String? = nil,
                badPaths: Int = 0) {
        self.gpuTime = gpuTime
        self.passes = passes
        self.failed = failed || failure != nil
        self.failure = failure
        self.badPaths = badPaths
    }

    /// Each pass's mean time a frame over the frames that ran it.
    public static func meanPasses(of timings: [FrameTiming]) -> [GPUPass: Double] {
        var sums: [GPUPass: (total: Double, frames: Int)] = [:]
        for timing in timings {
            for (pass, seconds) in timing.passes {
                sums[pass, default: (0, 0)].total += seconds
                sums[pass, default: (0, 0)].frames += 1
            }
        }
        return sums.mapValues { $0.total / Double($0.frames) }
    }
}

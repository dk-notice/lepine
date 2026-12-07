import Foundation
import Renderer

/// Performance → Ray Tracing Paths (step 12b): how many paths a pixel each ray-traced window frame
/// traces. Filling the GPU is the default (owner, 2026-12-06: image quality first, and a faster
/// GPU should look better without a code change); one a frame is the lighter choice, and the way
/// to save power at 60 or 30 fps.
enum RayTracingPaths: String, CaseIterable {
    /// As many as fit in the chosen frame rate's time (`PathBudget`).
    case fillGPU = "fill"
    /// One path a pixel, as before step 12b.
    case one
}

/// Finds how many ray-traced paths a pixel fit in each frame (step 12b): it watches each frame's
/// GPU time against the time between frames, adds a path while the GPU has room and takes one
/// away as soon as frames run long. Plain values in, a path count out, so it can be tested
/// without a window.
///
/// It goes up one path at a time and measures again, rather than working out from the numbers how
/// many would fit, because macOS slows the GPU's clock while it has time to spare: at 60 fps one
/// path took 5.46 ms at 1011 MHz but would take 3.60 at the top clock, 1578 MHz (step 11b-2,
/// [performance.md](../../docs/features/performance.md)). A sum from the slow clock's times would
/// stop well short of what fits.
///
/// A frame's GPU time is `FrameTiming.gpuTime`, each command buffer's start to end. It counts
/// time a frame waits behind the one before, so it overstates the work when the GPU can't keep
/// up, which only makes the budget back off sooner.
struct PathBudget {
    /// The most paths a frame traces: one batch (`RayTracedLighting.samplesPerBatch`), and far
    /// more than fit full screen at 30 fps on an M4 Max (about 8, from step 11b-2's 3.2 ms a path).
    static let most = 16
    /// A frame whose mean GPU time is under this share of the time between frames has room for
    /// another path; over `full`, it has one too many. Between the two it holds. First guesses,
    /// checked on the running window (step 12b): at 120 fps one path takes 89% (7.43 of 8.33 ms).
    /// Frames are also too many when `longFrames` or more in a period take longer than the time
    /// between frames, whatever the mean: each such frame misses a refresh. One alone is let pass
    /// (a stray slow frame shouldn't cost a path for 30 s).
    static let roomy = 0.80
    static let full = 0.92
    static let longFrames = 2
    /// After a change, the seconds its frames are left to arrive (GPU times come a frame or two
    /// late) and macOS to move the GPU's clock, before frames are judged again.
    static let settleTime = 0.5
    /// Seconds of frames judged together.
    static let period = 0.5
    /// After a path count ran long, how long the budget stays below it before trying it again
    /// (the GPU may be shared, or the clock may have changed).
    static let ceilingHold = 30.0

    /// Paths a pixel the next frame should trace.
    private(set) var paths = 1
    /// The time between frames and the drawable size the count was found for: a change of either
    /// starts again from one path. The display link's interval wobbles a little from frame to
    /// frame, so only a change of more than 10% counts (the rates are 30, 60 and 120 fps).
    private var conditions: (interval: Double, width: Int, height: Int)?
    /// When the count last changed (or started); timings before `settleTime` after it are dropped.
    private var changed = -Double.infinity
    /// The period being gathered: when it started, and its frames' GPU times.
    private var periodStart: Double?
    private var gpuTimes: [Double] = []
    private var failed = false
    /// After a failed frame, one path until this time, whatever starts the budget again (a new
    /// rate or size, ray tracing switched off and on), or those would climb straight back.
    private var failureHold: Double?
    /// A count that ran long, kept out of reach until the time given.
    private var ceiling: (paths: Int, until: Double)?

    /// Starts again from one path (a new rate or size, or a frame that didn't ray-trace), keeping
    /// a failed frame and its hold.
    mutating func restart() {
        let (failed, failureHold) = (self.failed, self.failureHold)
        self = PathBudget()
        self.failed = failed
        self.failureHold = failureHold
    }

    /// Notes one frame's GPU timing, arriving at `time` (seconds, any steady clock).
    mutating func record(_ timing: FrameTiming, at time: Double) {
        if timing.failed { failed = true }
        guard time - changed >= Self.settleTime else { return }
        if periodStart == nil { periodStart = time }
        gpuTimes.append(timing.gpuTime)
    }

    /// The paths a pixel for the next frame, drawn at `time` with `interval` seconds between
    /// frames into a drawable of `width` × `height` pixels.
    mutating func update(at time: Double, interval: Double, width: Int, height: Int) -> Int {
        if let conditions, abs(interval / conditions.interval - 1) > 0.1
            || conditions.width != width || conditions.height != height {
            // The work a path costs changes with the drawable's size, the room with the rate.
            restart()
        }
        if conditions == nil {
            conditions = (interval, width, height)
            changed = time
        }
        if failed {
            // A frame failed on the GPU (a hang, `docs/bugs.md`): back to one path for a while, in
            // case long frames are the cause.
            failed = false
            failureHold = time + Self.ceilingHold
            change(to: 1, ceiling: nil, at: time)
            return paths
        }
        if let failureHold, time >= failureHold { self.failureHold = nil }
        if let ceiling, time >= ceiling.until { self.ceiling = nil }
        guard let periodStart, time - periodStart >= Self.period, !gpuTimes.isEmpty else { return paths }
        let busy = gpuTimes.reduce(0, +) / Double(gpuTimes.count) / interval
        let long = gpuTimes.count { $0 > interval }
        let tooMany = busy > Self.full || long >= Self.longFrames
        if tooMany, paths > 1 {
            change(to: paths - 1, ceiling: (paths, time + Self.ceilingHold), at: time)
        } else if !tooMany, busy < Self.roomy, paths < Self.most, failureHold == nil,
                  paths + 1 < ceiling?.paths ?? .max {
            change(to: paths + 1, ceiling: ceiling, at: time)
        } else {
            self.periodStart = nil
            gpuTimes.removeAll(keepingCapacity: true)
        }
        return paths
    }

    private mutating func change(to newPaths: Int, ceiling newCeiling: (paths: Int, until: Double)?, at time: Double) {
        paths = newPaths
        ceiling = newCeiling
        changed = time
        periodStart = nil
        gpuTimes.removeAll(keepingCapacity: true)
    }
}

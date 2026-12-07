import Foundation
import Renderer
import Synchronization

/// Frames drawn and the GPU's time on each, summed up every half second for the statistics
/// overlay (View → Show Statistics). A debugging aid.
///
/// Plain values in, a summary out, so it can be tested without a window: the window reports each
/// frame it draws (`recordFrame(at:)`) and each GPU time as it arrives (`recordGPUTime(_:)`).
/// GPU times arrive a frame or two late, from Metal's completed handlers, so a summary's GPU
/// times are those that arrived during its period, not exactly its frames'.
struct FrameStatistics {
    struct Summary: Equatable {
        /// Frames drawn per second over the period.
        var framesPerSecond: Double
        /// The mean and the largest GPU time a frame, in seconds; nil if none arrived.
        var meanGPUTime: Double?
        var slowestGPUTime: Double?
        /// Each GPU pass's mean time a frame, in seconds (`PassTimer`); empty if none arrived.
        var passes: [GPUPass: Double] = [:]
        /// Since the window began measuring, not just this period (they are rare, step 12-3):
        /// frames that failed on the GPU, and ray-traced paths dropped as not finite.
        var failedFrames = 0
        var badPaths = 0
    }

    /// How long each summary covers, in seconds.
    var period = 0.5
    /// When the current period started; nil before the first frame.
    private var start: Double?
    private var lastFrame = 0.0
    private var frames = 0
    private var timings: [FrameTiming] = []
    private var failedFrames = 0
    private var badPaths = 0

    /// Notes a frame drawn at `time` (seconds, any steady clock). Returns a summary when this
    /// frame ends a period, and starts the next one. A gap longer than a period (the window
    /// minimized or covered, so not drawing) starts the clock again rather than counting as one
    /// very slow frame.
    mutating func recordFrame(at time: Double) -> Summary? {
        defer { lastFrame = time }
        guard let start, time - lastFrame <= period else {
            self.start = time  // the first frame only starts the clock: frames are counted as intervals
            frames = 0
            return nil
        }
        frames += 1
        let elapsed = time - start
        guard elapsed >= period else { return nil }
        let summary = Summary(
            framesPerSecond: Double(frames) / elapsed,
            meanGPUTime: timings.isEmpty ? nil : timings.map(\.gpuTime).reduce(0, +) / Double(timings.count),
            slowestGPUTime: timings.map(\.gpuTime).max(),
            passes: FrameTiming.meanPasses(of: timings),
            failedFrames: failedFrames, badPaths: badPaths)
        self.start = time
        frames = 0
        timings.removeAll(keepingCapacity: true)
        return summary
    }

    mutating func recordTiming(_ timing: FrameTiming) {
        timings.append(timing)
        if timing.failed { failedFrames += 1 }
        badPaths += timing.badPaths
    }

    /// Starts again, as when the overlay is shown after being hidden. The failed frames and
    /// dropped paths keep counting.
    mutating func reset() {
        start = nil
        frames = 0
        timings.removeAll()
    }
}

/// GPU frame times handed from Metal's completed handlers (any thread) to the window's draw loop
/// (main thread), which collects them each frame.
final class GPUTimeMailbox: Sendable {
    private let times = Mutex<[FrameTiming]>([])

    func post(_ timing: FrameTiming) {
        times.withLock { $0.append(timing) }
    }

    func collect() -> [FrameTiming] {
        times.withLock { times in
            defer { times.removeAll() }
            return times
        }
    }
}

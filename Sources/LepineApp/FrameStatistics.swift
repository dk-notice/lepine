import Foundation
import Synchronization

/// Frames drawn and the GPU's time on each, summed up every half second for the statistics
/// overlay (View → Show Statistics). A debugging aid; step 8's frame-timing check can use it too.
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
    }

    /// How long each summary covers, in seconds.
    var period = 0.5
    /// When the current period started; nil before the first frame.
    private var start: Double?
    private var lastFrame = 0.0
    private var frames = 0
    private var gpuTimes: [Double] = []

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
            meanGPUTime: gpuTimes.isEmpty ? nil : gpuTimes.reduce(0, +) / Double(gpuTimes.count),
            slowestGPUTime: gpuTimes.max())
        self.start = time
        frames = 0
        gpuTimes.removeAll(keepingCapacity: true)
        return summary
    }

    mutating func recordGPUTime(_ seconds: Double) {
        gpuTimes.append(seconds)
    }

    /// Starts again, as when the overlay is shown after being hidden.
    mutating func reset() {
        start = nil
        frames = 0
        gpuTimes.removeAll()
    }
}

/// GPU frame times handed from Metal's completed handlers (any thread) to the window's draw loop
/// (main thread), which collects them each frame.
final class GPUTimeMailbox: Sendable {
    private let times = Mutex<[Double]>([])

    func post(_ seconds: Double) {
        times.withLock { $0.append(seconds) }
    }

    func collect() -> [Double] {
        times.withLock { times in
            defer { times.removeAll() }
            return times
        }
    }
}

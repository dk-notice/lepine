import Foundation
import Synchronization

/// The control channel's `frames <seconds>` (step 11a): how well the window kept up over a stretch
/// of time. A debugging and measuring aid, and the only check that a frame doesn't stall (a frame
/// must be posed from one `Calibre.pose(at:)`: `state.md`, "Rules a step in any area can break").
///
/// Plain values in, a report out, so it can be tested without a window. For each frame the window
/// reports how long it took to prepare (CPU), and later, from Metal's handlers, its GPU time and
/// when it reached the screen next to when it was meant to (the display link's target).
struct FrameCheck {
    struct Report: Equatable {
        /// Frames prepared during the check.
        var frames: Int
        /// Refreshes at the chosen rate that showed no new frame: a gap of two intervals between
        /// frames on screen is one missed.
        var missedRefreshes: Int
        /// Frames prepared that never reached the screen (Metal reports them presented at 0).
        var notShown: Int
        /// GPU time a frame, mean and largest, in seconds; nil if none arrived.
        var meanGPUTime: Double?
        var slowestGPUTime: Double?
        /// The longest a frame took the CPU to prepare, in seconds.
        var slowestPreparation: Double
        /// How much later than its target a frame reached the screen, mean and largest, in
        /// seconds. The watch is posed for the target, so this is how far a frame's pose was off.
        var meanLateness: Double?
        var worstLateness: Double?
    }

    /// The seconds between refreshes at the chosen rate (or the display's, if it is slower).
    let interval: Double
    private var preparations: [Double] = []
    private var gpuTimes: [Double] = []
    private var presentations: [(target: Double, presented: Double)] = []

    init(interval: Double) {
        self.interval = interval
    }

    mutating func recordPreparation(_ seconds: Double) {
        preparations.append(seconds)
    }

    mutating func recordGPUTime(_ seconds: Double) {
        gpuTimes.append(seconds)
    }

    /// `presented` is 0 for a frame that never reached the screen; times on the host's media
    /// clock (`CACurrentMediaTime`).
    mutating func recordPresentation(target: Double, presented: Double) {
        presentations.append((target, presented))
    }

    var report: Report {
        let shown = presentations.filter { $0.presented > 0 }
        // Handlers may arrive out of order: sort by time on screen before taking the gaps.
        let times = shown.map(\.presented).sorted()
        var missed = 0
        for (earlier, later) in zip(times, times.dropFirst()) {
            // Rounded, so a gap a little long or short from the display's timing still counts
            // as the whole number of refreshes it spans.
            missed += max(0, Int(((later - earlier) / interval).rounded()) - 1)
        }
        let lateness = shown.map { max(0, $0.presented - $0.target) }
        return Report(
            frames: preparations.count,
            missedRefreshes: missed,
            notShown: presentations.count - shown.count,
            meanGPUTime: gpuTimes.isEmpty ? nil : gpuTimes.reduce(0, +) / Double(gpuTimes.count),
            slowestGPUTime: gpuTimes.max(),
            slowestPreparation: preparations.max() ?? 0,
            meanLateness: lateness.isEmpty ? nil : lateness.reduce(0, +) / Double(lateness.count),
            worstLateness: lateness.max())
    }

    /// The reply to `frames`, one line.
    static func text(for report: Report, seconds: Double, rate: Int) -> String {
        func ms(_ seconds: Double) -> String { String(format: "%.2f", seconds * 1000) }
        var parts = ["frames \(report.frames)", "missed \(report.missedRefreshes)", "not-shown \(report.notShown)"]
        if let mean = report.meanGPUTime, let slowest = report.slowestGPUTime {
            parts.append("gpu-ms \(ms(mean)) slowest-ms \(ms(slowest))")
        }
        parts.append("prepare-slowest-ms \(ms(report.slowestPreparation))")
        if let mean = report.meanLateness, let worst = report.worstLateness {
            parts.append("late-ms \(ms(mean)) worst-ms \(ms(worst))")
        }
        parts.append(String(format: "over %.0f s at %d fps", seconds, rate))
        return parts.joined(separator: " ")
    }
}

/// A `FrameCheck` that Metal's handlers (any thread) and the window's draw loop (main thread) can
/// both write to. Frames prepared while it is recording are handed it; their late results arrive
/// after it stops recording, and still count.
final class FrameCheckRecorder: Sendable {
    private let check: Mutex<FrameCheck>
    private let recording = Atomic<Bool>(true)

    init(interval: Double) {
        check = Mutex(FrameCheck(interval: interval))
    }

    var isRecording: Bool { recording.load(ordering: .relaxed) }

    func stopRecording() {
        recording.store(false, ordering: .relaxed)
    }

    func recordPreparation(_ seconds: Double) { check.withLock { $0.recordPreparation(seconds) } }
    func recordGPUTime(_ seconds: Double) { check.withLock { $0.recordGPUTime(seconds) } }
    func recordPresentation(target: Double, presented: Double) {
        check.withLock { $0.recordPresentation(target: target, presented: presented) }
    }

    var report: FrameCheck.Report { check.withLock { $0.report } }
}

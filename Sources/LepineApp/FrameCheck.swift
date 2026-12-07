import Foundation
import Renderer
import Synchronization

/// The control channel's `frames <seconds>` (step 11a): how well the window kept up over a stretch
/// of time. A debugging and measuring aid, and the only check that a frame doesn't stall (a frame
/// must be posed from one `Calibre.pose(at:)`: `state.md`, "Rules a step in any area can break").
///
/// Plain values in, a report out, so it can be tested without a window. For each frame the window
/// reports how long it took to prepare (CPU), and later, from Metal's handlers, its GPU time and
/// when it reached the screen next to the moment the watch was posed for.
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
        /// How far the moment a frame was posed for missed the moment it reached the screen, in
        /// seconds: the mean (positive: shown late) and the largest either way.
        var meanPoseError: Double?
        var worstPoseError: Double?
        /// Each GPU pass's mean time a frame, in seconds (`PassTimer`); empty if none arrived.
        var passes: [GPUPass: Double] = [:]
        /// Frames that failed on the GPU (`FrameTiming.failed`) and ray-traced paths dropped as
        /// not finite (`FrameTiming.badPaths`) (step 12-3).
        var failedFrames = 0
        var badPaths = 0
    }

    private var preparations: [Double] = []
    private var timings: [FrameTiming] = []
    private var presentations: [(posedFor: Double, presented: Double)] = []

    mutating func recordPreparation(_ seconds: Double) {
        preparations.append(seconds)
    }

    mutating func recordTiming(_ timing: FrameTiming) {
        timings.append(timing)
    }

    /// `presented` is 0 for a frame that never reached the screen; times on the host's media
    /// clock (`CACurrentMediaTime`).
    mutating func recordPresentation(posedFor: Double, presented: Double) {
        presentations.append((posedFor, presented))
    }

    /// `interval`: the seconds between refreshes at the rate the frames ran at.
    func report(interval: Double) -> Report {
        let shown = presentations.filter { $0.presented > 0 }
        // Handlers may arrive out of order: sort by time on screen before taking the gaps.
        let times = shown.map(\.presented).sorted()
        var missed = 0
        for (earlier, later) in zip(times, times.dropFirst()) {
            // Rounded, so a gap a little long or short from the display's timing still counts
            // as the whole number of refreshes it spans.
            missed += max(0, Int(((later - earlier) / interval).rounded()) - 1)
        }
        let errors = shown.map { $0.presented - $0.posedFor }
        let gpuTimes = timings.map(\.gpuTime)
        return Report(
            frames: preparations.count,
            missedRefreshes: missed,
            notShown: presentations.count - shown.count,
            meanGPUTime: gpuTimes.isEmpty ? nil : gpuTimes.reduce(0, +) / Double(gpuTimes.count),
            slowestGPUTime: gpuTimes.max(),
            slowestPreparation: preparations.max() ?? 0,
            meanPoseError: errors.isEmpty ? nil : errors.reduce(0, +) / Double(errors.count),
            worstPoseError: errors.map(abs).max(),
            passes: FrameTiming.meanPasses(of: timings),
            failedFrames: timings.filter(\.failed).count,
            badPaths: timings.map(\.badPaths).reduce(0, +))
    }

    /// Each pass's mean milliseconds in the order a frame runs them, as `stats` and `frames`
    /// end: "passes surfaces 0.81 ray-tracing 2.10 …"; empty when no pass was timed.
    static func passesText(_ passes: [GPUPass: Double]) -> String {
        let timed = GPUPass.allCases.compactMap { pass in
            passes[pass].map { "\(pass.rawValue) " + String(format: "%.2f", $0 * 1000) }
        }
        return timed.isEmpty ? "" : "passes " + timed.joined(separator: " ")
    }

    /// The macOS thermal state as `stats` and `frames` show it: nominal, fair, serious, critical.
    static func thermalText(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    /// The reply to `frames`, one line. `thermal`: the thermal state when it ended.
    static func text(for report: Report, seconds: Double, rate: Int,
                     thermal: ProcessInfo.ThermalState = .nominal) -> String {
        func ms(_ seconds: Double) -> String { String(format: "%.2f", seconds * 1000) }
        var parts = ["frames \(report.frames)", "missed \(report.missedRefreshes)", "not-shown \(report.notShown)",
                     "failed \(report.failedFrames)", "bad-paths \(report.badPaths)"]
        if let mean = report.meanGPUTime, let slowest = report.slowestGPUTime {
            parts.append("gpu-ms \(ms(mean)) slowest-ms \(ms(slowest))")
        }
        parts.append("prepare-slowest-ms \(ms(report.slowestPreparation))")
        if let mean = report.meanPoseError, let worst = report.worstPoseError {
            parts.append("pose-error-ms \(ms(mean)) worst-ms \(ms(worst))")
        }
        parts.append(String(format: "over %.2f s at %d fps", seconds, rate))
        parts.append("thermal \(thermalText(thermal))")
        let passes = passesText(report.passes)
        if !passes.isEmpty { parts.append(passes) }
        return parts.joined(separator: " ")
    }
}

/// A `FrameCheck` that Metal's handlers (any thread) and the window's draw loop (main thread) can
/// both write to. Frames prepared while it is recording are handed it; their late results arrive
/// after it stops recording, and still count.
final class FrameCheckRecorder: Sendable {
    private let check: Mutex<FrameCheck>
    private let recording = Atomic<Bool>(true)

    init() {
        check = Mutex(FrameCheck())
    }

    var isRecording: Bool { recording.load(ordering: .relaxed) }

    func stopRecording() {
        recording.store(false, ordering: .relaxed)
    }

    func recordPreparation(_ seconds: Double) { check.withLock { $0.recordPreparation(seconds) } }
    func recordTiming(_ timing: FrameTiming) { check.withLock { $0.recordTiming(timing) } }
    func recordPresentation(posedFor: Double, presented: Double) {
        check.withLock { $0.recordPresentation(posedFor: posedFor, presented: presented) }
    }

    func report(interval: Double) -> FrameCheck.Report { check.withLock { $0.report(interval: interval) } }

    /// One frame on its way to the screen during a check. Its presentation counts only once the
    /// frame has been rendered: a frame whose render failed has its drawable dropped, which
    /// Metal reports as presented at 0, and it would count as "not shown" with no frame drawn.
    final class PendingFrame: Sendable {
        private let recorder: FrameCheckRecorder
        private let posedFor: Double
        private let rendered = Atomic<Bool>(false)

        init(recorder: FrameCheckRecorder, posedFor: Double) {
            self.recorder = recorder
            self.posedFor = posedFor
        }

        func markRendered() {
            rendered.store(true, ordering: .sequentiallyConsistent)
        }

        /// From Metal's presented handler, after the render was committed (so after
        /// `markRendered`, which comes straight after the commit, or never).
        func presented(at time: Double) {
            guard rendered.load(ordering: .sequentiallyConsistent) else { return }
            recorder.recordPresentation(posedFor: posedFor, presented: time)
        }
    }
}

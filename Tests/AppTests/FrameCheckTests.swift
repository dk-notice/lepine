import Testing
@testable import LepineApp

/// The control channel's `frames` check (step 11a): missed refreshes counted from the gaps between
/// frames on screen, frames that never showed, and how far each frame's pose missed the moment it
/// reached the screen.
@Suite struct FrameCheckTests {
    private let interval = 1.0 / 120

    /// Records frames shown at the given refresh numbers, each on time.
    private func check(shownAt refreshes: [Int]) -> FrameCheck {
        var check = FrameCheck(interval: interval)
        for refresh in refreshes {
            let time = 100 + Double(refresh) * interval
            check.recordPreparation(0.001)
            check.recordPresentation(posedFor: time, presented: time)
        }
        return check
    }

    @Test func framesOnEveryRefreshMissNone() {
        let report = check(shownAt: Array(0..<120)).report
        #expect(report.frames == 120)
        #expect(report.missedRefreshes == 0)
        #expect(report.notShown == 0)
        #expect(report.worstPoseError == 0)
    }

    /// A gap of two intervals is one refresh missed; of four, three.
    @Test func gapsCountTheRefreshesTheySpan() {
        #expect(check(shownAt: [0, 1, 3, 4]).report.missedRefreshes == 1)
        #expect(check(shownAt: [0, 4, 5]).report.missedRefreshes == 3)
    }

    /// The display's timing wobbles: a gap a little long or short still counts as one interval.
    @Test func timingWobbleIsNotAMiss() {
        var check = FrameCheck(interval: interval)
        for (i, wobble) in [0.0, 0.0006, -0.0004, 0.0003, 0.0].enumerated() {
            let time = 100 + Double(i) * interval + wobble
            check.recordPresentation(posedFor: time, presented: time)
        }
        #expect(check.report.missedRefreshes == 0)
    }

    /// Metal's handlers can arrive out of order; the gaps are taken in screen order.
    @Test func presentationsAreSortedBeforeTakingGaps() {
        var check = FrameCheck(interval: interval)
        for refresh in [2, 0, 1, 3] {
            let time = 100 + Double(refresh) * interval
            check.recordPresentation(posedFor: time, presented: time)
        }
        #expect(check.report.missedRefreshes == 0)
    }

    /// A frame presented at 0 never reached the screen: counted apart, left out of the gaps and
    /// the pose errors.
    @Test func framesNeverShownAreCountedApart() {
        var check = check(shownAt: [0, 1, 2])
        check.recordPresentation(posedFor: 100 + 3 * interval, presented: 0)
        let report = check.report
        #expect(report.notShown == 1)
        #expect(report.missedRefreshes == 0)
        #expect(report.worstPoseError == 0)
    }

    /// A frame shown a refresh after the moment it was posed for was 8.3 ms off; one shown early
    /// counts against the mean, and by its size towards the worst.
    @Test func poseErrorIsTheGapFromPoseToScreen() {
        var check = FrameCheck(interval: interval)
        check.recordPresentation(posedFor: 100, presented: 100)
        check.recordPresentation(posedFor: 100 + interval, presented: 100 + 2 * interval)
        #expect(abs((check.report.worstPoseError ?? 0) - interval) < 1e-9)
        #expect(abs((check.report.meanPoseError ?? 0) - interval / 2) < 1e-9)
        check.recordPresentation(posedFor: 100 + 4 * interval, presented: 100 + 2 * interval)
        #expect(abs((check.report.worstPoseError ?? 0) - 2 * interval) < 1e-9)
        #expect(abs((check.report.meanPoseError ?? 0) - -interval / 3) < 1e-9)
    }

    @Test func gpuTimesAndPreparationAreSummed() {
        var check = FrameCheck(interval: interval)
        check.recordGPUTime(0.003)
        check.recordGPUTime(0.005)
        check.recordPreparation(0.001)
        check.recordPreparation(0.004)
        let report = check.report
        #expect(abs((report.meanGPUTime ?? 0) - 0.004) < 1e-12)
        #expect(report.slowestGPUTime == 0.005)
        #expect(report.slowestPreparation == 0.004)
    }

    @Test func replyIsOneLineWithEveryNumber() {
        var check = check(shownAt: [0, 1, 3])
        check.recordGPUTime(0.0035)
        let text = FrameCheck.text(for: check.report, seconds: 60, rate: 120)
        #expect(text == "frames 3 missed 1 not-shown 0 gpu-ms 3.50 slowest-ms 3.50 prepare-slowest-ms 1.00 "
            + "pose-error-ms 0.00 worst-ms 0.00 over 60.00 s at 120 fps")
    }

    /// The recorder hands frames' late results to the check even after it stops recording.
    @Test func recorderKeepsLateResults() {
        let recorder = FrameCheckRecorder(interval: interval)
        recorder.recordPreparation(0.001)
        recorder.stopRecording()
        #expect(!recorder.isRecording)
        recorder.recordGPUTime(0.002)
        recorder.recordPresentation(posedFor: 100, presented: 100)
        #expect(recorder.report.frames == 1)
        #expect(recorder.report.slowestGPUTime == 0.002)
    }
}

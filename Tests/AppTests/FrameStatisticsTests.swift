import CoreGraphics
import Renderer
import Testing
@testable import LepineApp

/// The statistics overlay's numbers: frames per second and GPU time a frame, summed up every half
/// second.
@Suite struct FrameStatisticsTests {
    @Test func countsFramesPerSecondOverEachHalfSecond() {
        var statistics = FrameStatistics()
        #expect(statistics.recordFrame(at: 10) == nil)  // the first frame only starts the clock
        // 60 more frames at 120 a second: the 60th ends the half second.
        var summaries: [FrameStatistics.Summary] = []
        for frame in 1...60 {
            if let summary = statistics.recordFrame(at: 10 + Double(frame) / 120) { summaries.append(summary) }
        }
        #expect(summaries.count == 1)
        #expect(abs(summaries[0].framesPerSecond - 120) < 1e-9)
        #expect(summaries[0].meanGPUTime == nil)  // no GPU time arrived

        // The next period starts where the last ended: 30 frames at 60 a second.
        var next: FrameStatistics.Summary?
        for frame in 1...30 {
            next = statistics.recordFrame(at: 10.5 + Double(frame) / 60) ?? next
        }
        #expect(abs((next?.framesPerSecond ?? 0) - 60) < 1e-9)
    }

    @Test func givesTheMeanAndSlowestGPUTimeOfThePeriod() {
        var statistics = FrameStatistics()
        _ = statistics.recordFrame(at: 0)
        for time in [0.002, 0.004, 0.009] { statistics.recordTiming(FrameTiming(gpuTime: time)) }
        let summary = statistics.recordFrame(at: 0.5)
        #expect(abs((summary?.meanGPUTime ?? 0) - 0.005) < 1e-12)
        #expect(summary?.slowestGPUTime == 0.009)

        // Times reported in one period don't carry over into the next.
        statistics.recordTiming(FrameTiming(gpuTime: 0.001))
        let next = statistics.recordFrame(at: 1.0)
        #expect(next?.meanGPUTime == 0.001)
        #expect(next?.slowestGPUTime == 0.001)
    }

    /// Failed frames and dropped paths are rare, so `stats` gives them since measuring began:
    /// they carry over from period to period and through a reset (step 12-3).
    @Test func failedFramesAndDroppedPathsAddUpSinceTheStart() {
        var statistics = FrameStatistics()
        _ = statistics.recordFrame(at: 0)
        statistics.recordTiming(FrameTiming(gpuTime: 0.004, failed: true, badPaths: 2))
        let first = statistics.recordFrame(at: 0.5)
        #expect(first?.failedFrames == 1)
        #expect(first?.badPaths == 2)
        statistics.reset()
        _ = statistics.recordFrame(at: 10)
        statistics.recordTiming(FrameTiming(gpuTime: 0.004, badPaths: 1))
        let later = statistics.recordFrame(at: 10.5)
        #expect(later?.failedFrames == 1)
        #expect(later?.badPaths == 3)
    }

    @Test func resetStartsTheClockAgain() {
        var statistics = FrameStatistics()
        _ = statistics.recordFrame(at: 0)
        statistics.recordTiming(FrameTiming(gpuTime: 0.003))
        statistics.reset()
        // After a pause (the overlay hidden), the gap isn't counted as one slow frame.
        #expect(statistics.recordFrame(at: 100) == nil)
        let summary = statistics.recordFrame(at: 100.5)
        #expect(summary?.framesPerSecond == 2)
        #expect(summary?.meanGPUTime == nil)
    }

    @Test func aPauseInDrawingStartsTheClockAgain() {
        var statistics = FrameStatistics()
        _ = statistics.recordFrame(at: 0)
        _ = statistics.recordFrame(at: 0.1)
        // Ten seconds without a frame (the window minimized): not one frame in 10 s.
        #expect(statistics.recordFrame(at: 10.1) == nil)
        let summary = statistics.recordFrame(at: 10.6)
        #expect(summary?.framesPerSecond == 2)
    }

    @Test func mailboxHandsOverEachTimeOnce() {
        let mailbox = GPUTimeMailbox()
        mailbox.post(FrameTiming(gpuTime: 0.001))
        mailbox.post(FrameTiming(gpuTime: 0.002))
        #expect(mailbox.collect().map(\.gpuTime) == [0.001, 0.002])
        #expect(mailbox.collect().isEmpty)
    }

    /// The overlay names the paths a pixel each ray-traced frame traces (step 12b), and only when
    /// ray tracing.
    @MainActor @Test func overlayNamesThePathsWhenRayTracing() {
        let summary = FrameStatistics.Summary(framesPerSecond: 60)
        let size = CGSize(width: 100, height: 100)
        let traced = StatisticsOverlay.text(for: summary, lighting: .live(.accumulation), paths: 3,
                                            antialiasing: true, drawableSize: size)
        #expect(traced.contains("Ray-traced, accumulation, 3 paths, antialiased"))
        let one = StatisticsOverlay.text(for: summary, lighting: .live(.accumulation), paths: 1,
                                         antialiasing: true, drawableSize: size)
        #expect(one.contains("accumulation, 1 path, antialiased"))
        let studio = StatisticsOverlay.text(for: summary, lighting: .studio, paths: 3, antialiasing: true,
                                            drawableSize: size)
        #expect(!studio.contains("path"))
    }
}

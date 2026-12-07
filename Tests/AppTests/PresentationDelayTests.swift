import Testing
@testable import LepineApp

/// The delay between the display link's target and a frame reaching the screen (step 11a), which
/// each frame's pose is moved by.
@Suite struct PresentationDelayTests {
    @Test func startsAtZeroAndTakesTheFirstFrameWhole() {
        var delay = PresentationDelay()
        #expect(delay.seconds == 0)
        delay.record(target: 100, presented: 100.025)
        #expect(abs(delay.seconds - 0.025) < 1e-12)
    }

    /// A steady delay is learned exactly; one odd frame moves it only a tenth of the way.
    @Test func oneOddFrameMovesItALittle() {
        var delay = PresentationDelay()
        for frame in 0..<50 {
            let target = 100 + Double(frame) / 120
            delay.record(target: target, presented: target + 0.025)
        }
        #expect(abs(delay.seconds - 0.025) < 1e-12)
        delay.record(target: 101, presented: 101.035)
        #expect(abs(delay.seconds - 0.026) < 1e-12)
    }

    /// Frames never shown, shown before their target, or held up by a stall tell nothing about
    /// the steady delay.
    @Test func ignoresFramesThatTellNothing() {
        var delay = PresentationDelay()
        delay.record(target: 100, presented: 100.025)
        delay.record(target: 101, presented: 0)
        delay.record(target: 102, presented: 101.99)
        delay.record(target: 103, presented: 103.5)
        #expect(abs(delay.seconds - 0.025) < 1e-12)
    }

    @Test func resetForgetsTheEstimate() {
        var delay = PresentationDelay()
        delay.record(target: 100, presented: 100.025)
        delay.reset()
        #expect(delay.seconds == 0)
        delay.record(target: 101, presented: 101)
        #expect(delay.seconds == 0)
    }
}

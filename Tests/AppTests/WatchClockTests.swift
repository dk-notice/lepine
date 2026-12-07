import Foundation
import Testing
@testable import LepineApp
@testable import Movement

/// The Time menu: the time shown runs slower, faster or not at all from the moment a speed is
/// chosen, and going back to real time shows the real time again.
@Suite struct WatchClockTests {
    private let zone = TimeZone(identifier: "Europe/Zurich")!
    /// 2026-12-05 10:08:30 in Zurich (UTC+1).
    private let start = Date(timeIntervalSince1970: 1_796_461_710)

    @Test func realTimeShowsTheLocalTime() {
        let clock = WatchClock()
        #expect(clock.time(at: start, in: zone) == WatchTime(date: start, timeZone: zone))
        #expect(clock.time(at: start, in: zone).secondsSinceMidnight == 36_510)
    }

    @Test func slowMotionRunsAtItsFractionFromWhenItWasChosen() {
        var clock = WatchClock()
        clock.setSpeed(.hundredth, at: start, in: zone)
        let later = clock.time(at: start + 10, in: zone).secondsSinceMidnight
        #expect(abs(later - (36_510 + 0.1)) < 1e-6)
        // Changing to another slow speed carries on from the time shown.
        clock.setSpeed(.tenth, at: start + 10, in: zone)
        #expect(abs(clock.time(at: start + 20, in: zone).secondsSinceMidnight - (36_510 + 0.1 + 1)) < 1e-6)
    }

    @Test func realTimeAgainShowsTheRealTime() {
        var clock = WatchClock()
        clock.setSpeed(.tenth, at: start, in: zone)
        clock.setSpeed(.realTime, at: start + 60, in: zone)
        #expect(clock.time(at: start + 60, in: zone) == WatchTime(date: start + 60, timeZone: zone))
    }

    /// The control channel's `stopped` (step 11b) holds the time shown, and slow motion or real
    /// time carry on from there.
    @Test func stoppedHoldsTheTimeShown() {
        var clock = WatchClock()
        clock.setSpeed(.stopped, at: start, in: zone)
        #expect(clock.time(at: start + 60, in: zone).secondsSinceMidnight == 36_510)
        clock.setSpeed(.tenth, at: start + 60, in: zone)
        #expect(abs(clock.time(at: start + 70, in: zone).secondsSinceMidnight - (36_510 + 1)) < 1e-6)
    }

    /// Fast motion (step 13c): ×3600 shows an hour a second, carrying on across midnight.
    @Test func fastMotionRunsAtItsMultipleFromWhenItWasChosen() {
        var clock = WatchClock()
        clock.setSpeed(.times60, at: start, in: zone)
        #expect(abs(clock.time(at: start + 10, in: zone).secondsSinceMidnight - (36_510 + 600)) < 1e-6)
        clock.setSpeed(.times3600, at: start + 10, in: zone)
        // 14 seconds at an hour a second: 10:18:30 plus 14 hours is 00:18:30 the next day.
        #expect(abs(clock.time(at: start + 24, in: zone).secondsSinceMidnight - (18 * 60 + 30)) < 1e-6)
        clock.setSpeed(.realTime, at: start + 24, in: zone)
        #expect(clock.time(at: start + 24, in: zone) == WatchTime(date: start + 24, timeZone: zone))
    }

    /// Time → Faster and Slower step through every choice in order, Paused at the slow end and
    /// ×3600 at the fast end, and go no further.
    @Test func fasterAndSlowerStepThroughEveryChoice() {
        let order: [WatchClock.Speed] = [.stopped, .thousandth, .hundredth, .tenth, .realTime, .times10, .times60, .times3600]
        #expect(WatchClock.Speed.allCases == order)
        for (slow, fast) in zip(order, order.dropFirst()) {
            #expect(slow.faster == fast)
            #expect(fast.slower == slow)
        }
        #expect(WatchClock.Speed.stopped.slower == nil)
        #expect(WatchClock.Speed.times3600.faster == nil)
    }
}

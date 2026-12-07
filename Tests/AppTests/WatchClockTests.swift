import Foundation
import Testing
@testable import LepineApp
@testable import Movement

/// Slow motion: the time shown runs slower from the moment it is chosen, and going back to real
/// time shows the real time again.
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
}

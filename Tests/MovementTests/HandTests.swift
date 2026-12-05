import Foundation
import Testing
@testable import Movement

@Suite struct HandTests {
    private func time(_ hour: Double, _ minute: Double, _ second: Double) -> WatchTime {
        WatchTime(secondsSinceMidnight: hour * 3600 + minute * 60 + second)
    }

    /// Hand angles in turns (0..<1) clockwise from 12, so the expectations read like a dial.
    private func turns(_ hand: Hand, at t: WatchTime) -> Double {
        let value = hand.angle(at: t) / (2 * .pi)
        return value > 1 - 1e-12 ? 0 : value
    }

    @Test func allHandsPointAtTwelveAtMidnightAndNoon() {
        for t in [time(0, 0, 0), time(12, 0, 0)] {
            for hand in Hand.allCases {
                #expect(abs(turns(hand, at: t)) < 1e-12, "\(hand) at \(t.secondsSinceMidnight) s")
            }
        }
    }

    @Test func handsAtTenEightThirty() {
        let t = time(10, 8, 30)
        #expect(abs(turns(.hour, at: t) - (10 + 8.5 / 60) / 12) < 1e-12)
        #expect(abs(turns(.minute, at: t) - 8.5 / 60) < 1e-12)
        #expect(abs(turns(.seconds, at: t) - 0.5) < 1e-12)
    }

    /// 3:00 and 18:45: the hour hand a quarter round, then three quarters less a sixteenth.
    @Test func hourHandMovesWithTheMinutes() {
        #expect(abs(turns(.hour, at: time(3, 0, 0)) - 0.25) < 1e-12)
        #expect(abs(turns(.hour, at: time(18, 45, 0)) - 6.75 / 12) < 1e-12)
        #expect(abs(turns(.minute, at: time(18, 45, 0)) - 0.75) < 1e-12)
    }

    /// The same moment, read in two time zones 5½ hours apart: the hour hand is 5½ hours on and
    /// the minute hand half a turn on; the seconds hand doesn't change.
    @Test func timeZoneChangeMovesTheHourAndMinuteHands() throws {
        let moment = Date(timeIntervalSince1970: 1_796_000_000)
        let utc = WatchTime(date: moment, timeZone: try #require(TimeZone(identifier: "UTC")))
        let india = WatchTime(date: moment, timeZone: try #require(TimeZone(identifier: "Asia/Kolkata")))
        func difference(_ hand: Hand) -> Double {
            let d = turns(hand, at: india) - turns(hand, at: utc)
            return d - d.rounded(.down)
        }
        #expect(abs(difference(.hour) - 5.5 / 12) < 1e-9)
        #expect(abs(difference(.minute) - 0.5) < 1e-9)
        #expect(abs(difference(.seconds)) < 1e-9)
    }

    /// The hands carried round the center axis are stacked with a gap, so they pass without
    /// touching; each is placed where its spec says it is thick.
    @Test func hourAndMinuteHandsDontTouch() {
        let hour = Hand.hour.part, minute = Hand.minute.part
        #expect(minute.top < hour.bottom - 0.2)
    }

    /// Each hand's part is placed so the hand points at 12 when its arbor is at its phase.
    @Test func handsAreMountedToPointAtTwelve() {
        for hand in Hand.allCases {
            let mounted = GoingTrain.phase(of: hand.arbor) + hand.part.mountingAngle
            #expect(abs(mounted - .pi / 2) < 1e-12, "\(hand)")
        }
    }
}

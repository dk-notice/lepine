import Foundation
import Testing
@testable import Movement

@Suite struct WatchTimeTests {
    /// A fixed moment, given as local wall-clock fields in `zone`.
    private func date(_ year: Int, _ month: Int, _ day: Int,
                      _ hour: Int, _ minute: Int, _ second: Int, nanosecond: Int = 0,
                      in zone: String) throws -> (Date, TimeZone) {
        let timeZone = try #require(TimeZone(identifier: zone))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = DateComponents(year: year, month: month, day: day, hour: hour,
                                        minute: minute, second: second, nanosecond: nanosecond)
        return (try #require(calendar.date(from: components)), timeZone)
    }

    @Test func dialReadsLocalWallClockTime() throws {
        let (date, zone) = try date(2026, 12, 4, 10, 8, 30, nanosecond: 250_000_000,
                                    in: "Europe/Paris")
        let time = WatchTime(date: date, timeZone: zone)
        #expect(abs(time.secondsSinceMidnight - (10 * 3600 + 8 * 60 + 30.25)) < 1e-6)
    }

    @Test func secondsOutsideOneDayWrapIntoIt() {
        #expect(WatchTime(secondsSinceMidnight: 90_000).secondsSinceMidnight == 3_600)
        #expect(WatchTime(secondsSinceMidnight: -60).secondsSinceMidnight == 86_340)
    }

    @Test func midnightReadsZero() throws {
        let (date, zone) = try date(2026, 12, 4, 0, 0, 0, in: "America/New_York")
        #expect(WatchTime(date: date, timeZone: zone).secondsSinceMidnight == 0)
    }

    @Test func sameMomentReadsDifferentlyInAnotherTimeZone() throws {
        let (date, paris) = try date(2026, 12, 4, 10, 8, 30, in: "Europe/Paris")
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))  // 8 hours ahead in December
        #expect(WatchTime(date: date, timeZone: paris).secondsSinceMidnight == 10 * 3600 + 8 * 60 + 30)
        #expect(WatchTime(date: date, timeZone: tokyo).secondsSinceMidnight == 18 * 3600 + 8 * 60 + 30)
    }

    /// On the day clocks go forward, only 2.5 hours have passed by 03:30, but the dial reads 03:30.
    @Test func dialFollowsTheClockOnTheDayClocksGoForward() throws {
        let (date, zone) = try date(2026, 3, 8, 3, 30, 0, in: "America/New_York")
        #expect(WatchTime(date: date, timeZone: zone).secondsSinceMidnight == 3.5 * 3600)
    }
}

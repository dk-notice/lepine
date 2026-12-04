import Foundation

/// The time a watch shows: the reading on the dial, as seconds since local midnight
/// (0 ..< 86,400), including the fraction of a second.
///
/// Every moving part's angle is derived from this one number through the gear train, never
/// accumulated frame by frame, so the time shown can't drift (CLAUDE.md, "Architecture").
/// Movement never reads the system clock: the caller passes in the moment and the time zone.
public struct WatchTime: Sendable, Equatable {
    public static let secondsPerDay = 86_400.0

    public let secondsSinceMidnight: Double

    public init(secondsSinceMidnight: Double) {
        self.secondsSinceMidnight = secondsSinceMidnight
    }

    /// The dial reading at `date` in `timeZone`.
    ///
    /// Built from the wall-clock offset, not from "time elapsed since midnight": on the day
    /// clocks go forward, 03:30 has only 2.5 hours elapsed since midnight, but the dial must
    /// still read 03:30.
    public init(date: Date, timeZone: TimeZone) {
        let offset = Double(timeZone.secondsFromGMT(for: date))
        let local = date.timeIntervalSince1970 + offset
        var seconds = local.truncatingRemainder(dividingBy: Self.secondsPerDay)
        if seconds < 0 { seconds += Self.secondsPerDay }  // dates before 1970
        self.secondsSinceMidnight = seconds
    }
}

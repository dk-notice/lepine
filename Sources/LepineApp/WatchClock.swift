import Foundation
import Movement

/// The time each frame shows: the real local time, or in slow motion a time that runs at a tenth
/// or a hundredth of real speed from the moment slow motion was chosen. A beat of the escapement
/// lasts 8.3 ms, about one frame at real speed; at 1/100 it lasts most of a second. Going back to
/// real time jumps back to the real time.
///
/// Still a time, not a running total: each frame's time is worked out from the clock and the one
/// moment the speed last changed, so even slowed it can't drift (`CLAUDE.md`, "Architecture").
/// The time zone is read on every call as `autoupdatingCurrent`, the form Apple gives for
/// tracking the Mac's zone (not checked by changing the zone while Lepine runs).
struct WatchClock {
    /// `stopped` is the control channel's only (step 11b): the picture holds still, so the
    /// window's grain can be measured settling against a still of the same moment.
    enum Speed: Double, CaseIterable {
        case realTime = 1, tenth = 0.1, hundredth = 0.01, stopped = 0
    }

    private(set) var speed = Speed.realTime
    /// While slowed: the real moment the speed last changed, and the watch time shown then.
    private var anchor: (date: Date, seconds: Double)?

    func time(at date: Date, in timeZone: TimeZone = .autoupdatingCurrent) -> WatchTime {
        guard let anchor else { return WatchTime(date: date, timeZone: timeZone) }
        return WatchTime(secondsSinceMidnight: anchor.seconds + date.timeIntervalSince(anchor.date) * speed.rawValue)
    }

    /// Changes speed at `date`, carrying on from the time shown then; back to real time, it
    /// shows the real time again.
    mutating func setSpeed(_ newSpeed: Speed, at date: Date, in timeZone: TimeZone = .autoupdatingCurrent) {
        guard newSpeed != speed else { return }
        anchor = newSpeed == .realTime ? nil : (date, time(at: date, in: timeZone).secondsSinceMidnight)
        speed = newSpeed
    }
}

import Foundation
import Movement

/// The time each frame shows: the real local time, or a time that runs slower or faster than real
/// time (or not at all, paused) from the moment that speed was chosen. A beat of the escapement
/// lasts 8.3 ms, about one frame at real speed; at 1/100 it lasts most of a second. Fast speeds
/// show the slow wheels and hands turning: at ×3600 the hour hand goes round in 12 seconds.
/// Going back to real time jumps back to the real time.
///
/// Still a time, not a running total: each frame's time is worked out from the clock and the one
/// moment the speed last changed, so even at another speed it can't drift (`CLAUDE.md`, "Architecture").
/// The time zone is read on every call as `autoupdatingCurrent`, the form Apple gives for
/// tracking the Mac's zone (not checked by changing the zone while Lepine runs).
struct WatchClock {
    /// View → Speed's choices, slowest first, so View → Faster and Slower step along this order.
    /// `stopped` is View → Speed → Paused (step 13c; the control channel's since step 11b, to
    /// measure the window's grain settling against a still of the same moment).
    enum Speed: Double, CaseIterable {
        case stopped = 0, thousandth = 0.001, hundredth = 0.01, tenth = 0.1, realTime = 1
        case times10 = 10, times60 = 60, times3600 = 3600

        /// The next choice up the list, or nil at its fast end.
        var faster: Speed? {
            let index = Self.allCases.firstIndex(of: self)! + 1
            return index < Self.allCases.count ? Self.allCases[index] : nil
        }

        /// The next choice down the list, or nil at its slow end.
        var slower: Speed? {
            let index = Self.allCases.firstIndex(of: self)! - 1
            return index >= 0 ? Self.allCases[index] : nil
        }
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

extension WatchClock.Speed {
    /// The name View → Speed shows, also added to the window's title while not real time.
    var title: String {
        switch self {
        case .stopped: "Paused"
        case .thousandth: "1/1000 Speed"
        case .hundredth: "1/100 Speed"
        case .tenth: "1/10 Speed"
        case .realTime: "Real Time"
        case .times10: "×10 Speed"
        case .times60: "×60 Speed"
        case .times3600: "×3600 Speed"
        }
    }
}

import Foundation

/// Lighting → Moving Light (step 15): the studio turns slowly about the movement's axis
/// (`RenderScene.lightTurn`), so its lamps' highlights and shadows travel round the parts. It
/// runs on the wall clock, not the watch's, so the Time menu's speeds and Paused leave it turning.
/// Each time it is switched on it starts from the studio's usual place; off, the studio stands
/// there again, the picture as before step 15.
struct MovingLight {
    /// Seconds a whole turn takes: slow enough that a highlight drifts rather than spins
    /// (chosen by eye, step 15).
    static let secondsPerTurn = 60.0

    /// When it was switched on; nil while off.
    private var start: Date?

    /// Switched on or off at `date`; switching on again while on changes nothing.
    mutating func set(_ on: Bool, at date: Date) {
        if !on {
            start = nil
        } else if start == nil {
            start = date
        }
    }

    /// Radians the studio is turned about +Z at `date`: 0 while off, then a whole turn every
    /// `secondsPerTurn`, clockwise seen from the dial (the way the hands go), kept within one turn
    /// so a long run loses no precision in single floats.
    func turn(at date: Date) -> Float {
        guard let start else { return 0 }
        let turns = max(date.timeIntervalSince(start), 0) / Self.secondsPerTurn
        return Float((turns - turns.rounded(.down)) * 2 * .pi)
    }
}

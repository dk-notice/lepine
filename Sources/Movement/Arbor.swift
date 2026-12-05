/// The turning axles of the movement: the going train, from the barrel (power) to the escape
/// wheel, the motion works under the dial (`MotionWorks`), the pallet arbor, on which the
/// pallet fork rocks (`PalletFork`), and the balance staff (`Balance`). Each geared arbor carries a wheel and most a pinion. The hands ride on three of them: the minute hand on the center arbor (through the
/// cannon pinion), the hour hand on the hour wheel, the small-seconds hand on the fourth arbor.
public enum Arbor: CaseIterable, Sendable {
    case barrel, center, third, fourth, escape
    /// The minute wheel turns on a stud fixed to the main plate; the hour wheel turns loose
    /// round the cannon pinion, on the center arbor's axis.
    case minuteWheel, hourWheel
    /// Rocks between two bankings instead of turning; not geared to the others
    /// (`GoingTrain.arbors` leaves it out).
    case palletFork
    /// Swings back and forth on its staff (`Balance`); not geared to the others either.
    case balance
}

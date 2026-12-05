/// A turning axle of a movement, by name. Each calibre lists its own (`Calibre.arbors`); the
/// names below are those of the ETA 6497, which other calibres of its family reuse for the same
/// parts. Each geared arbor carries a wheel and most a pinion. The hands ride on three of them:
/// the minute hand on the center arbor (through the cannon pinion), the hour hand on the hour
/// wheel, the small-seconds hand on the fourth arbor.
public struct Arbor: Hashable, Sendable, CustomStringConvertible {
    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    public var description: String { name }

    /// The going train, from the barrel (power) to the escape wheel.
    public static let barrel = Arbor("barrel")
    public static let center = Arbor("center")
    public static let third = Arbor("third")
    public static let fourth = Arbor("fourth")
    public static let escape = Arbor("escape")
    /// The motion works (`MotionWorks`): the minute wheel turns on a stud fixed to the main
    /// plate; the hour wheel turns loose round the cannon pinion, on the center arbor's axis.
    public static let minuteWheel = Arbor("minuteWheel")
    public static let hourWheel = Arbor("hourWheel")
    /// Rocks between two bankings instead of turning (`PalletFork`); not geared to the others.
    public static let palletFork = Arbor("palletFork")
    /// Swings back and forth on its staff (`Balance`); not geared to the others either.
    public static let balance = Arbor("balance")
}

extension Arbor: CaseIterable {
    /// The ETA 6497's arbors (`Calibre.eta6497.arbors`), from before calibres existed.
    public static var allCases: [Arbor] { ETA6497.arbors }
}

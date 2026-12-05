import Foundation

/// Two gears in mesh: the driver's teeth push the driven gear's.
public struct Meshing: Sendable {
    public var driver: Arbor, driverGear: WheelSpec
    public var driven: Arbor, drivenGear: WheelSpec

    public init(driver: Arbor, driverGear: WheelSpec, driven: Arbor, drivenGear: WheelSpec) {
        self.driver = driver
        self.driverGear = driverGear
        self.driven = driven
        self.drivenGear = drivenGear
    }
}

/// How a calibre's geared arbors turn together: from its meshings and the arbors' axes, each
/// arbor's beats per turn, direction and phase. The same rules for any calibre; only the data
/// differs.
///
/// **Motion.** The train doesn't sweep: the escapement holds it still and releases it once per
/// beat (`LeverEscapement`). So every angle comes from the number of beats since midnight
/// (fractional during a beat), through the gear ratios, never from frame-to-frame steps
/// (CLAUDE.md, "Architecture"). Each arbor turns once every `beatsPerTurn(of:)` beats, a whole
/// number, so its angle is exact at any time of day: on the ETA 6497-2, the fourth wheel (small
/// seconds) every 360 beats, 1° a beat; the center wheel (minutes) every 21,600, once an hour.
///
/// Angles in radians, counterclockwise seen from the back (+Z), in the frame the axes are given
/// in (`Placement`).
public struct GearTrain: Sendable {
    /// In order of power flow.
    public let meshings: [Meshing]
    /// Every geared arbor, in the order they first appear in `meshings`.
    public let arbors: [Arbor]
    private let axes: [Arbor: SIMD2<Double>]
    private let beatsPerTurnTable: [Arbor: Int]
    private let phases: [Arbor: Double]
    private let counterclockwise: [Arbor: Bool]

    /// - Parameters:
    ///   - escape: the arbor the escapement steps, half a tooth of `escapeTeeth` a beat.
    ///   - minuteArbor: carries the minute hand: at phase 0, and turning clockwise seen from
    ///     the dial (counterclockwise from the back); each mesh reverses the direction.
    public init(meshings: [Meshing], axes: [Arbor: SIMD2<Double>], escape: Arbor, escapeTeeth: Int,
                minuteArbor: Arbor) {
        self.meshings = meshings
        self.axes = axes
        var arbors: [Arbor] = []
        for m in meshings {
            for a in [m.driver, m.driven] where !arbors.contains(a) { arbors.append(a) }
        }
        self.arbors = arbors
        beatsPerTurnTable = Self.propagate(
            meshings, arbors: arbors, from: escape, 2 * escapeTeeth,
            driver: { m, drivenBeats in Self.wholeBeats(drivenBeats, m.driverGear, m.drivenGear, m.driver) },
            driven: { m, driverBeats in Self.wholeBeats(driverBeats, m.drivenGear, m.driverGear, m.driven) })
        counterclockwise = Self.propagate(meshings, arbors: arbors, from: minuteArbor, true,
                                          driver: { !$1 }, driven: { !$1 })
        phases = Self.propagate(
            meshings, arbors: arbors, from: minuteArbor, 0,
            driver: { m, drivenPhase in Self.driverPhase(Self.contact(m, axes), drivenPhase: drivenPhase) },
            driven: { m, driverPhase in Self.drivenPhase(Self.contact(m, axes), driverPhase: driverPhase) })
    }

    /// Where the arbor's axis crosses the plate.
    public func axis(of arbor: Arbor) -> SIMD2<Double> {
        guard let axis = axes[arbor] else { preconditionFailure("\(arbor) has no axis in this train") }
        return axis
    }

    /// The arbor's angle after any number of beats, including fractions (the escapement's
    /// motion during a beat, and checking that the teeth mesh). At 0 beats every arbor is at its
    /// `phase(of:)`.
    public func angle(of arbor: Arbor, beats: Double) -> Double {
        let period = Double(beatsPerTurn(of: arbor))
        let turns = beats.truncatingRemainder(dividingBy: period) / period
        let direction = turnsCounterclockwise(arbor) ? 1.0 : -1.0
        return direction * 2 * .pi * turns + phase(of: arbor)
    }

    /// Beats for one turn of the arbor. The escape wheel moves half a tooth per beat; across each
    /// mesh, the arbor's beats per turn scale by its own gear's teeth over its partner's (up the
    /// going train to the barrel, and on from the center arbor through the motion works).
    public func beatsPerTurn(of arbor: Arbor) -> Int {
        guard let beats = beatsPerTurnTable[arbor] else { preconditionFailure("\(arbor) is not geared") }
        return beats
    }

    /// Seen from the back.
    public func turnsCounterclockwise(_ arbor: Arbor) -> Bool {
        guard let ccw = counterclockwise[arbor] else { preconditionFailure("\(arbor) is not geared") }
        return ccw
    }

    /// Each arbor's angle at 0 beats, chosen so that meshing teeth interlock instead of
    /// overlapping. The minute arbor is at 0; the others follow from it, mesh by mesh. A gear at
    /// angle 0 has a tooth centered on +X (`WheelShape`).
    public func phase(of arbor: Arbor) -> Double {
        guard let phase = phases[arbor] else { preconditionFailure("\(arbor) is not geared") }
        return phase
    }

    // MARK: - Working it out

    private static func wholeBeats(_ beats: Int, _ own: WheelSpec, _ partner: WheelSpec, _ arbor: Arbor) -> Int {
        let product = beats * own.toothCount
        precondition(product % partner.toothCount == 0,
                     "\(arbor): the gear ratio must give a whole number of beats per turn")
        return product / partner.toothCount
    }

    /// A value for every arbor, from one arbor's, worked out across each mesh in turn in
    /// whichever direction it is reached: `driver` gives a driver's value from its driven
    /// gear's, `driven` the other way. The meshings form a chain with no loops, so each arbor is
    /// reached once.
    private static func propagate<Value>(_ meshings: [Meshing], arbors: [Arbor], from start: Arbor, _ value: Value,
                                         driver: (Meshing, Value) -> Value,
                                         driven: (Meshing, Value) -> Value) -> [Arbor: Value] {
        var known: [Arbor: Value] = [start: value]
        while known.count < arbors.count {
            let before = known.count
            for m in meshings {
                if let v = known[m.driver], known[m.driven] == nil { known[m.driven] = driven(m, v) }
                if let v = known[m.driven], known[m.driver] == nil { known[m.driver] = driver(m, v) }
            }
            precondition(known.count > before, "an arbor is in no meshing")
        }
        return known
    }

    /// The mesh is right when, as a driver tooth points straight at the driven axis, the driven
    /// gear has the middle of a gap pointing straight back. From any position the two then roll
    /// together: the driven gear turns the other way by driver teeth / driven teeth as much.
    private static func contact(_ m: Meshing, _ axes: [Arbor: SIMD2<Double>])
        -> (driver: Double, driven: Double, ratio: Double) {
        let d = axes[m.driven]! - axes[m.driver]!
        let towardsDriven = atan2(d.y, d.x)
        let gapCenter = Double.pi / Double(m.drivenGear.toothCount)
        return (towardsDriven, towardsDriven + .pi - gapCenter,
                Double(m.driverGear.toothCount) / Double(m.drivenGear.toothCount))
    }

    private static func drivenPhase(_ c: (driver: Double, driven: Double, ratio: Double), driverPhase: Double) -> Double {
        c.driven - c.ratio * (driverPhase - c.driver)
    }

    private static func driverPhase(_ c: (driver: Double, driven: Double, ratio: Double), drivenPhase: Double) -> Double {
        c.driver - (drivenPhase - c.driven) / c.ratio
    }
}

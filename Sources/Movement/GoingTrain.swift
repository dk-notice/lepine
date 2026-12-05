import Foundation

/// The going train of the ETA 6497-2: where each wheel, pinion and arbor sits; and the angle of
/// every arbor of the movement at any moment, the motion works' (`MotionWorks`) included, since
/// they are driven from the center arbor.
///
/// **Motion.** The train doesn't sweep: the escapement holds it still and releases it once per
/// beat, 6 times a second, for about 8 ms (`Escapement`). So every angle comes from the number of
/// beats since midnight (`Escapement.trainBeats(at:)`, fractional during a beat), through the gear
/// ratios, never from frame-to-frame steps (CLAUDE.md, "Architecture"). Each arbor turns once
/// every `beatsPerTurn(of:)` beats, a whole number, so its angle is exact at any time of day: the
/// fourth wheel (small seconds) every 360 beats, 1° a beat; the center wheel (minutes) every
/// 21,600, once an hour.
///
/// **Sources.** Tooth counts: the 6497 in ETA's training tool, as listed by horology-student.org
/// ("Unitas/ETA 6497"). They give 21,600 beats an hour, the 6497-2's rate. Positions and sizes:
/// measured from Steen Winther's GrabCAD model of the 6497-1 with `scripts/measure-cad.py`
/// ("measured" below); the 6497-1 and -2 share the layout. That model's own tooth counts (84 on
/// the center, third and fourth wheels, 12 leaves on the third and fourth pinions) are not used:
/// they give 49 turns of the fourth wheel per turn of the center wheel, not 60. Barrel and center pinion counts are the model's, as no
/// published count was found.
///
/// **Frame.** Millimeters, the main plate's center (the center wheel's axis) at the origin, +Z
/// towards the back. Angles in radians, counterclockwise seen from the back (+Z).
public enum GoingTrain {
    /// ETA 6497-2: 21,600 beats an hour (3 Hz balance). Owner, 2026-12-04: model the -2, whose
    /// tooth counts are published, rather than the -1 (18,000 an hour), whose counts aren't.
    public static let beatsPerSecond = 6.0

    // MARK: - Wheels and pinions

    // Modules: each meshing pair shares one, set so its pitch radii add up to the measured
    // distance between the two axes (`GoingTrainTests` checks within 0.005 mm). Thicknesses,
    // rims, spokes and hubs measured; the arbor hole is the arbor's measured diameter.

    /// Barrel: the drum holding the mainspring, with teeth round one end. 90 teeth (the model's).
    static let barrelTeeth = WheelSpec(toothCount: 90, module: 0.1765, thickness: 0.5,
                                       spokeCount: 0, spokeWidth: 0, rimWidth: 0, hubDiameter: 0,
                                       arborHoleDiameter: 2.5)
    /// 18 leaves (the model's).
    static let centerPinion = WheelSpec.pinion(leaves: 18, module: 0.1765, thickness: 1.4)
    /// 80 teeth (published).
    static let centerWheel = WheelSpec(toothCount: 80, module: 0.1474, thickness: 0.24,
                                       spokeCount: 5, spokeWidth: 0.594, rimWidth: 0.5,
                                       hubDiameter: 4.56, arborHoleDiameter: 1.2)
    /// 10 leaves (published).
    static let thirdPinion = WheelSpec.pinion(leaves: 10, module: 0.1474, thickness: 0.6)
    /// 60 teeth (published).
    static let thirdWheel = WheelSpec(toothCount: 60, module: 0.1457, thickness: 0.3,
                                      spokeCount: 5, spokeWidth: 0.292, rimWidth: 0.5,
                                      hubDiameter: 3.016, arborHoleDiameter: 0.56)
    /// 8 leaves (published).
    static let fourthPinion = WheelSpec.pinion(leaves: 8, module: 0.1457, thickness: 1.3)
    /// 120 teeth (published).
    static let fourthWheel = WheelSpec(toothCount: 120, module: 0.0725, thickness: 0.3,
                                       spokeCount: 5, spokeWidth: 0.303, rimWidth: 0.5,
                                       hubDiameter: 3.016, arborHoleDiameter: 0.56)
    /// 10 leaves (published).
    static let escapePinion = WheelSpec.pinion(leaves: 10, module: 0.0725, thickness: 0.98)
    /// 15 club teeth (published count, measured profile: `ClubTooth`), tips 3.25 mm out. It works
    /// the pallet stones rather than meshing with a gear, so its module is unused; 0.36 is kept
    /// from the stand-in with ordinary teeth it had before step 5a.
    static let escapeWheel = WheelSpec(form: .clubTooth(.eta6497), toothCount: 15, module: 0.36, thickness: 0.1,
                                       spokeCount: 4, spokeWidth: 0.294, rimWidth: 0.25,
                                       hubDiameter: 1.4, arborHoleDiameter: 0.27)

    // MARK: - Layout

    /// The arbors of the going train and the motion works: all but the pallet fork, which rocks
    /// rather than turns (`Escapement`).
    public static let arbors = Arbor.allCases.filter { $0 != .palletFork && $0 != .balance }

    /// Where each arbor's axis crosses the plate (measured). The fork's: `Watch.axis(of:)`.
    public static func axis(of arbor: Arbor) -> SIMD2<Double> {
        switch arbor {
        case .palletFork, .balance: preconditionFailure("not part of the going train: use Watch.axis(of:)")
        case .barrel: [-8.4, 4.5]
        case .center: [0, 0]
        case .third: [-2.6623, -6.0741]
        case .fourth: [0, -10.25]
        case .escape: [4.697, -10.646]
        // Motion works (measured): the minute wheel's stud, and the hour wheel round the center.
        case .minuteWheel: [4.6096, 2.3970]
        case .hourWheel: [0, 0]
        }
    }

    /// Every part of the going train, with its height (measured). `Watch.parts` adds the rest.
    public static let parts: [TrainPart] = [
        TrainPart("barrel teeth", on: .barrel, .toothed(barrelTeeth), .brass, from: -0.05, to: 0.45),
        // The model's drum is 7.6 mm in radius beside the third wheel; 7.35 here, because the
        // published 60-tooth third wheel is larger than the model's 84-tooth one and would touch
        // it (`TrainClearanceTests`).
        TrainPart("barrel drum", on: .barrel, .round(radius: 7.35, holeRadius: 1.25), .brass, from: -1.3, to: -0.05),
        // The barrel arbor isn't a separate part in the model; this one fills the drum's hole
        // up to where the ratchet wheel sits (step 6).
        TrainPart("barrel arbor", on: .barrel, .round(radius: 1.2, holeRadius: 0), .steel, from: -1.3, to: 1.2),

        TrainPart("center pinion", on: .center, .toothed(centerPinion), .steel, from: -0.51, to: 0.89),
        TrainPart("center wheel", on: .center, .toothed(centerWheel), .brass, from: 0.89, to: 1.13),
        TrainPart("center arbor", on: .center, .round(radius: 0.6, holeRadius: 0), .steel, from: -1.41, to: 2.0),
        // Inside the cannon pinion (`MotionWorks`); the model's is 0.375 mm in radius there.
        TrainPart("center arbor, dial end", on: .center, .round(radius: 0.375, holeRadius: 0), .steel, from: -3.52, to: -1.41),

        TrainPart("third pinion", on: .third, .toothed(thirdPinion), .steel, from: 0.61, to: 1.21),
        TrainPart("third wheel", on: .third, .toothed(thirdWheel), .brass, from: -0.69, to: -0.39),
        TrainPart("third arbor", on: .third, .round(radius: 0.28, holeRadius: 0), .steel, from: -2.1, to: 1.87),

        TrainPart("fourth pinion", on: .fourth, .toothed(fourthPinion), .steel, from: -1.45, to: -0.15),
        TrainPart("fourth wheel", on: .fourth, .toothed(fourthWheel), .brass, from: -0.15, to: 0.15),
        TrainPart("fourth arbor", on: .fourth, .round(radius: 0.28, holeRadius: 0), .steel, from: -2.99, to: 1.76),

        TrainPart("escape pinion", on: .escape, .toothed(escapePinion), .steel, from: -0.27, to: 0.71),
        TrainPart("escape wheel", on: .escape, .toothed(escapeWheel), .brass, from: -1.35, to: -1.25,
                  mountingAngle: Escapement.wheelMounting),
        TrainPart("escape arbor", on: .escape, .round(radius: 0.135, holeRadius: 0), .steel, from: -2.1, to: 1.92),
    ]

    /// Two gears in mesh: the driver's teeth push the driven gear's.
    public struct Meshing: Sendable {
        public var driver: Arbor, driverGear: WheelSpec
        public var driven: Arbor, drivenGear: WheelSpec
    }

    /// The train in order of power flow.
    public static let meshings: [Meshing] = [
        Meshing(driver: .barrel, driverGear: barrelTeeth, driven: .center, drivenGear: centerPinion),
        Meshing(driver: .center, driverGear: centerWheel, driven: .third, drivenGear: thirdPinion),
        Meshing(driver: .third, driverGear: thirdWheel, driven: .fourth, drivenGear: fourthPinion),
        Meshing(driver: .fourth, driverGear: fourthWheel, driven: .escape, drivenGear: escapePinion),
    ]

    // MARK: - Motion

    /// Whole beats since midnight on the dial: the train is locked between beats, and each beat's
    /// motion (`Escapement`) ends on the beat.
    public static func beatCount(at time: WatchTime) -> Double {
        (time.secondsSinceMidnight * beatsPerSecond).rounded(.down)
    }

    /// The arbor's angle at `time`, moving during each beat as the escapement lets it.
    public static func angle(of arbor: Arbor, at time: WatchTime) -> Double {
        angle(of: arbor, beats: Escapement.trainBeats(at: time))
    }

    /// The arbor's angle after any number of beats, including fractions (the escapement's
    /// motion during a beat, and checking that the teeth mesh). At 0 beats every arbor is at its
    /// `phase(of:)`.
    public static func angle(of arbor: Arbor, beats: Double) -> Double {
        let period = Double(beatsPerTurn(of: arbor))
        let turns = beats.truncatingRemainder(dividingBy: period) / period
        let direction = turnsCounterclockwise(arbor) ? 1.0 : -1.0
        return direction * 2 * .pi * turns + phase(of: arbor)
    }

    /// Beats for one turn of the arbor. The escape wheel moves half a tooth per beat; across each
    /// mesh, the arbor's beats per turn scale by its own gear's teeth over its partner's (up the
    /// going train to the barrel, and on from the center arbor through the motion works).
    public static func beatsPerTurn(of arbor: Arbor) -> Int {
        beatsPerTurnTable[arbor]!
    }

    private static let beatsPerTurnTable: [Arbor: Int] = propagate(
        from: .escape, 2 * escapeWheel.toothCount,
        driver: { m, drivenBeats in wholeBeats(drivenBeats, m.driverGear, m.drivenGear, m.driver) },
        driven: { m, driverBeats in wholeBeats(driverBeats, m.drivenGear, m.driverGear, m.driven) })

    private static func wholeBeats(_ beats: Int, _ own: WheelSpec, _ partner: WheelSpec, _ arbor: Arbor) -> Int {
        let product = beats * own.toothCount
        precondition(product % partner.toothCount == 0,
                     "\(arbor): the gear ratio must give a whole number of beats per turn")
        return product / partner.toothCount
    }

    /// Seen from the back. The center wheel (minute hand), fourth wheel (seconds hand) and hour
    /// wheel turn clockwise seen from the dial, so counterclockwise from the back; each mesh
    /// reverses.
    public static func turnsCounterclockwise(_ arbor: Arbor) -> Bool {
        switch arbor {
        case .center, .fourth, .hourWheel: true
        case .barrel, .third, .escape, .minuteWheel: false
        case .palletFork, .balance: preconditionFailure("not geared: Watch.pose(at:)")
        }
    }

    /// Each arbor's angle at 0 beats, chosen so that meshing teeth interlock instead of
    /// overlapping. The center arbor is at 0; the others follow from it, mesh by mesh. A gear at
    /// angle 0 has a tooth centered on +X (`WheelShape`).
    public static func phase(of arbor: Arbor) -> Double {
        phases[arbor]!
    }

    private static let phases: [Arbor: Double] = propagate(
        from: .center, 0,
        driver: { m, drivenPhase in driverPhase(m, drivenPhase: drivenPhase) },
        driven: { m, driverPhase in drivenPhase(m, driverPhase: driverPhase) })

    /// A value for every arbor, from one arbor's, worked out across each mesh in turn in
    /// whichever direction it is reached: `driver` gives a driver's value from its driven
    /// gear's, `driven` the other way. The meshings form a chain with no loops, so each arbor is
    /// reached once.
    private static func propagate<Value>(from start: Arbor, _ value: Value,
                                         driver: (Meshing, Value) -> Value,
                                         driven: (Meshing, Value) -> Value) -> [Arbor: Value] {
        var known: [Arbor: Value] = [start: value]
        while known.count < arbors.count {
            let before = known.count
            for m in Watch.meshings {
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
    private static func contact(_ m: Meshing) -> (driver: Double, driven: Double, ratio: Double) {
        let d = axis(of: m.driven) - axis(of: m.driver)
        let towardsDriven = atan2(d.y, d.x)
        let gapCenter = Double.pi / Double(m.drivenGear.toothCount)
        return (towardsDriven, towardsDriven + .pi - gapCenter,
                Double(m.driverGear.toothCount) / Double(m.drivenGear.toothCount))
    }

    private static func drivenPhase(_ m: Meshing, driverPhase: Double) -> Double {
        let c = contact(m)
        return c.driven - c.ratio * (driverPhase - c.driver)
    }

    private static func driverPhase(_ m: Meshing, drivenPhase: Double) -> Double {
        let c = contact(m)
        return c.driver - (drivenPhase - c.driven) / c.ratio
    }
}

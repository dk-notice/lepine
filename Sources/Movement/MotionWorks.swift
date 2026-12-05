/// The motion works: the gears under the dial that turn the hour hand once for every twelve turns
/// of the minute hand. The cannon pinion, a friction fit on the center arbor, carries the minute
/// hand and drives the minute wheel; the minute wheel's pinion drives the hour wheel, which turns
/// loose round the cannon pinion and carries the hour hand.
///
/// **Sources.** Everything measured from Steen Winther's GrabCAD model of the 6497-1 (positions,
/// heights, tooth counts, sizes), with `scripts/measure-cad.py` (its motion-works section, the
/// last lines it prints). The counts, 36/12 × 40/10 = 12, agree with Stirky's diagram of the
/// 6497 motion works on Watch Repair Talk ("Diagram for 6497 motion works", April 2024); ETA's
/// documents give none. Each meshing pair's module is set so its pitch radii add up to the
/// measured axis distance, 5.1956 mm.
public enum MotionWorks {
    /// 12 leaves, the cannon pinion's toothed foot (measured).
    static let cannonPinion = WheelSpec.pinion(leaves: 12, module: 0.21648, thickness: 0.49)
    /// 36 teeth (measured). The model's three windows are rounded; here they are the usual
    /// straight spokes, 1.6 mm wide (chosen) so the windows show from hub to rim.
    static let minuteWheel = WheelSpec(toothCount: 36, module: 0.21648, thickness: 0.45,
                                       spokeCount: 3, spokeWidth: 1.6, rimWidth: 0.9,
                                       hubDiameter: 2.8, arborHoleDiameter: 0)
    /// 10 leaves (measured).
    static let minutePinion = WheelSpec.pinion(leaves: 10, module: 0.20782, thickness: 0.45)
    /// 40 teeth, a solid disc (measured). Its 1.5 mm hole is chosen, not measured (the model shows
    /// no bore), to clear the cannon pinion's pipe by 0.185 mm.
    static let hourWheel = WheelSpec(toothCount: 40, module: 0.20782, thickness: 0.3,
                                     spokeCount: 0, spokeWidth: 0, rimWidth: 0, hubDiameter: 0,
                                     arborHoleDiameter: 1.5)

    /// Every part, with its height (measured). Under the main plate, so all below z 0. The
    /// pipes are simplified to one outer radius each (the model's steps a little along their
    /// length: cannon pinion 0.53–0.70, hour wheel 0.95–1.0); the hour wheel pipe's bore
    /// (radius 0.75, 1.5 across) is chosen like the hour wheel's hole.
    public static let parts: [TrainPart] = [
        TrainPart("cannon pinion", on: .center, .toothed(cannonPinion), .steel, from: -1.9, to: -1.41),
        TrainPart("cannon pinion pipe", on: .center, .round(radius: 0.565, holeRadius: 0), .steel, from: -3.93, to: -1.9),
        TrainPart("minute wheel", on: .minuteWheel, .toothed(minuteWheel), .brass, from: -1.85, to: -1.4),
        TrainPart("minute pinion", on: .minuteWheel, .toothed(minutePinion), .steel, from: -2.3, to: -1.85),
        TrainPart("hour wheel", on: .hourWheel, .toothed(hourWheel), .brass, from: -2.2, to: -1.9),
        TrainPart("hour wheel pipe", on: .hourWheel, .round(radius: 0.95, holeRadius: 0.75), .brass, from: -3.55, to: -2.2),
    ]

    /// The cannon pinion drives the minute wheel; the minute pinion drives the hour wheel.
    public static let meshings: [GoingTrain.Meshing] = [
        GoingTrain.Meshing(driver: .center, driverGear: cannonPinion, driven: .minuteWheel, drivenGear: minuteWheel),
        GoingTrain.Meshing(driver: .minuteWheel, driverGear: minutePinion, driven: .hourWheel, drivenGear: hourWheel),
    ]
}

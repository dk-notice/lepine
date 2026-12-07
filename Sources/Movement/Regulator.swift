import Foundation

/// What holds the hairspring's outer end, on the balance cock round its shock setting: the
/// **stud**, a post the spring's end is pinned into, hanging from the **stud carrier**; and the
/// **regulator**, whose two **regulator pins** stand either side of the spring a little before
/// the stud. Turning the regulator by its long **index** arm slides the pins along the spring,
/// changing the length that breathes and so the watch's rate. Not modeled: it stands where the
/// model has it.
///
/// Fixed parts (`FramePart`), steel, shown and hidden with Movement → Frame. The carrier's and the
/// regulator's rings sit on the cock round the upper shock setting's rim (2.0 mm, up to 1.72).
///
/// **Sources.** Measured from the GrabCAD model (parts 41, 40, 42, 43 and 44 of its VRML export:
/// stud, pins, stud carrier, regulator and index) on height maps sampled every 0.1 mm (0.025 at
/// the stud and pins): ring radii, heights, where the arms end. The model's pins are one slotted
/// post (a "boot"); drawn here as the usual pair of round pins.
public enum Regulator {
    static var axis: SIMD2<Double> { Balance.axis }
    static func degrees(_ d: Double) -> Double { d * Double.pi / 180 }
    static func polar(_ radius: Double, _ angle: Double) -> SIMD2<Double> {
        axis + radius * SIMD2(cos(angle), sin(angle))
    }
    static func ring(_ outer: Double, _ inner: Double) -> FlatRegion { .subtracting(.disc(axis, outer), .disc(axis, inner)) }

    // MARK: - Stud

    /// Where the spring's end is: the stud's axis (`Hairspring`).
    static var studCenter: SIMD2<Double> { polar(Hairspring.studRadius, Hairspring.studAngle) }

    /// A post 0.4 mm across round the spring's end, from 0.17 up to 0.76, then a block up to the
    /// carrier (heights measured: 0.17, 0.76, the carrier's underside 1.27; the post's width
    /// measured; the block drawn round, 0.8 mm across, where the model's is about 1.1 by 0.85).
    public static var stud: FramePart {
        FramePart("hairspring stud", [
            FramePart.Slab(.disc(studCenter, 0.2), from: 0.17, to: 0.76),
            FramePart.Slab(.disc(studCenter, 0.4), from: 0.76, to: 1.27),
        ], metal: .steel)
    }

    /// A ring 2.05 to 2.6 mm round the balance's axis (measured 2.1 to 2.6; inner edge kept 0.05 mm
    /// clear of the setting's rim) with an arm out to the stud, z 1.27 to 1.37 (measured).
    public static var studCarrier: FramePart {
        FramePart("stud carrier", [
            FramePart.Slab(.union([ring(2.6, 2.05), .slot(from: polar(2.4, Hairspring.studAngle), to: studCenter, radius: 0.4)]),
                           from: 1.27, to: 1.37),
        ], metal: .steel)
    }

    // MARK: - Regulator

    /// Round the balance's axis where the pins stand: −121.9° (measured), on the spring's outer
    /// arc (radius 3.96, `Hairspring`).
    static let pinAngle = degrees(-121.9)
    /// Each pin 0.15 mm across, its edge 0.01 mm from the strip's face (the strip is 0.05 mm).
    static let pinRadius = 0.075
    static var pinCenters: [SIMD2<Double>] {
        let offset = Hairspring.width / 2 + 0.01 + pinRadius
        return [polar(Hairspring.studRadius - offset, pinAngle), polar(Hairspring.studRadius + offset, pinAngle)]
    }

    /// Hanging from the regulator's short arm (1.37) down past the spring to 0.27 (measured).
    public static var pins: FramePart {
        FramePart("regulator pins", [
            FramePart.Slab(.union(pinCenters.map { .disc($0, pinRadius) }), from: 0.27, to: 1.37),
        ], metal: .steel)
    }

    /// The index arm's tip, 6.78 mm out at 58° (measured), clear of the balance-cock screw.
    static let indexAngle = degrees(58), indexLength = 6.78

    /// Two layers (heights and ring radii measured): a ring with the short arm to the pins, z 1.37
    /// to 1.47; above it a narrower ring (to 2.32 mm) with the index arm, z 1.47 to 1.57. The arms'
    /// widths (0.7 mm; the index tapering from 0.9 to 0.3) are fitted to the model by eye.
    public static var regulator: FramePart {
        let along = SIMD2(cos(indexAngle), sin(indexAngle)), across = SIMD2(-along.y, along.x)
        let index = FlatRegion.polygon([
            axis + 2.1 * along - 0.45 * across, axis + indexLength * along - 0.15 * across,
            axis + indexLength * along + 0.15 * across, axis + 2.1 * along + 0.45 * across,
        ])
        let middle = (pinCenters[0] + pinCenters[1]) / 2
        return FramePart("regulator", [
            FramePart.Slab(.union([ring(2.6, 2.05), .slot(from: polar(2.4, pinAngle), to: middle, radius: 0.35)]),
                           from: 1.37, to: 1.47),
            FramePart.Slab(.subtracting(.union([.disc(axis, 2.32), index]), .disc(axis, 2.05)), from: 1.47, to: 1.57),
        ], metal: .steel)
    }

    /// The parts that hold the spring itself, so stand in the circle it fills: checked against it
    /// by its true shape (`RegulatorTests`), not as that circle.
    public static var holdingTheSpring: [String] { [stud.name, pins.name] }

    public static var parts: [FramePart] { [studCarrier, stud, regulator, pins] }
}

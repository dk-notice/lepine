import Foundation

/// The bridges: brass plates screwed to the main plate's back that hold the arbors' upper pivots.
/// The **barrel bridge** holds the barrel and the center arbor; the **train-wheel bridge** the
/// third, fourth and escape arbors; the **balance cock**, a single arm fixed at one end, the
/// balance staff; and the **pallet bridge**, under the balance, the pallet arbor. Each is a stack
/// of slabs (`FramePart`): where a wheel passes under a bridge, the bridge's underside is cut
/// away (a **relief**); where a wheel will sit on top (the ratchet and crown wheels, step 6b), its
/// top is cut down (a **recess**).
///
/// **Sources.** Measured from the GrabCAD model (parts 65, 21, 33 and 58 of its VRML export) on
/// height maps sampled every 0.1 mm: a few corners of each outline, the rim they follow, heights
/// and hole radii. Outlines are drawn as straight edges between those corners, clipped by the
/// rim, rather than traced; the corners are good to about 0.1 mm.
public enum Bridges {
    static func axis(_ arbor: Arbor) -> SIMD2<Double> { Watch.axis(of: arbor) }

    /// The bridges' outer edge (measured): just inside the main plate's.
    static let rim = FlatRegion.disc([0, 0], 18.15)
    /// The bridges' back faces (measured): 1.95 mm above the plate, 1.96 for the train-wheel
    /// bridge.
    static let top = 1.95

    /// Over the center wheel (6.04 mm, up to 1.13): both the barrel and train-wheel bridges are
    /// cut away underneath, up to 1.3 (measured: 1.30 and 1.31).
    static let centerWheelRelief = FlatRegion.disc(axis(.center), 6.25)

    // MARK: - Barrel bridge

    /// From the rim at the lower left along a nearly level edge, up past the barrel's window to a
    /// corner right of the center, then straight up to the rim (corners measured).
    static let barrelBridgeOutline = FlatRegion.intersection([rim, .polygon([
        [-11.2, -9.7], [-5.0, -2.8], [1.7, -2.3], [10.3, 5.2], [10.3, 25], [-25, 25], [-25, -9.75],
    ])])

    /// Ratchet wheel recess round the barrel (radius 7.3 mm, floor 1.2) and crown wheel recess
    /// (4.6 mm round a point 11.1 mm towards the crown, floor 1.05): measured. Where the ratchet
    /// recess meets the center wheel's relief nothing is left, which opens a window over the
    /// barrel's teeth and the center pinion, as on the model.
    static let ratchetRecess = FlatRegion.disc(axis(.barrel), 7.3)
    static let crownWheelRecess = FlatRegion.disc([0, 11.1], 4.6)
    /// Over the barrel's teeth (8.12 mm, up to 0.45): cut away up to 0.55 (measured).
    static let barrelRelief = FlatRegion.disc(axis(.barrel), 8.35)

    /// Holes for the barrel arbor's bearing (the arbor's top is 1.2 mm round, so 1.22; the model's
    /// hole is 1.1 for its thinner arbor) and the center arbor's jewel (1.25, measured).
    static let barrelBridgeHoles = FlatRegion.union([.disc(axis(.barrel), 1.22), .disc(axis(.center), 1.25)])

    public static let barrelBridge: FramePart = {
        func slab(cutting cuts: [FlatRegion], from bottom: Double, to top: Double) -> FramePart.Slab {
            FramePart.Slab(.subtracting(barrelBridgeOutline, .union([barrelBridgeHoles] + cuts)), from: bottom, to: top)
        }
        return FramePart("barrel bridge", [
            slab(cutting: [barrelRelief, centerWheelRelief], from: 0, to: 0.55),
            slab(cutting: [centerWheelRelief], from: 0.55, to: 1.05),
            slab(cutting: [centerWheelRelief, crownWheelRecess], from: 1.05, to: 1.2),
            slab(cutting: [centerWheelRelief, crownWheelRecess, ratchetRecess], from: 1.2, to: 1.3),
            slab(cutting: [crownWheelRecess, ratchetRecess], from: 1.3, to: top),
        ])
    }()

    // MARK: - Train-wheel bridge

    /// A wedge from a short edge just below the center down to the rim (corners measured: the
    /// short edge at y −3.7 from x −3.5 to −0.8, its sides meeting the rim at (−12.2, −13.3) and
    /// (12.3, −13.3)).
    static let trainWheelBridgeOutline: FlatRegion = {
        let left: SIMD2<Double> = [-3.5, -3.7], right: SIMD2<Double> = [-0.8, -3.7]
        let leftRim: SIMD2<Double> = [-12.2, -13.3], rightRim: SIMD2<Double> = [12.3, -13.3]
        return .intersection([rim, .polygon([
            left, left + 2 * (leftRim - left), right + 2 * (rightRim - right), right,
        ])])
    }()

    /// Holes for the jewels (measured: 1.0 mm at the third and fourth arbors, 0.9 at the escape).
    static let trainWheelBridgeHoles = FlatRegion.union([
        .disc(axis(.third), 1.0), .disc(axis(.fourth), 1.0), .disc(axis(.escape), 0.9),
    ])

    public static let trainWheelBridge: FramePart = {
        let outline = FlatRegion.subtracting(trainWheelBridgeOutline, trainWheelBridgeHoles)
        return FramePart("train-wheel bridge", [
            // Over the fourth wheel (4.42 mm, up to 0.15) and the balance's rim (6.67 mm, up to
            // 0.05), which the bridge's edge passes 6.4 mm from: drawn from this model's parts.
            FramePart.Slab(.subtracting(outline, .union([
                centerWheelRelief, .disc(axis(.fourth), 4.6), .disc(axis(.balance), 6.9),
            ])), from: 0, to: 0.3),
            FramePart.Slab(.subtracting(outline, centerWheelRelief), from: 0.3, to: 1.31),
            FramePart.Slab(outline, from: 1.31, to: 1.96),
        ])
    }()

    // MARK: - Balance cock

    /// An arm from a foot screwed to the plate near the rim, ending in a round boss over the
    /// balance (radius 2.12 mm) that will hold its shock setting (step 6b). Corners measured.
    static let balanceCockOutline = FlatRegion.intersection([rim, .union([
        .polygon([[9.0, -1.67], [12.0, 5.0], [12.0, 9.0], [14.0, 11.3], [22, 11.3], [22, -0.5],
                  [15.7, -0.7], [12.5, -4.5]]),
        .disc(axis(.balance), 2.12),
    ])])

    /// Where the cock stands on the plate: all but what lies over the balance's shelf (7.42 mm,
    /// `MainPlate`), whose rim rises just above the plate (to 0.05). Over the balance, the arm's
    /// underside is at 0.75, above the hairspring (0.55); its top at 1.25 (measured).
    public static let balanceCock: FramePart = {
        let hole = FlatRegion.disc(axis(.balance), 1.22)   // the shock setting's seat (measured)
        let outline = FlatRegion.subtracting(balanceCockOutline, hole)
        return FramePart("balance cock", [
            FramePart.Slab(.subtracting(outline, .disc(axis(.balance), 7.42)), from: 0, to: 0.75),
            FramePart.Slab(outline, from: 0.75, to: 1.25),
        ])
    }()

    // MARK: - Pallet bridge

    /// A round plate under the balance (radius 5.74 mm round its axis, measured) with a lobe
    /// round the pallet arbor's jewel, set in the main plate's balance pocket between z −1.0 and
    /// −0.4 (measured). A window round the balance staff (1.85 mm, measured) lets the rollers and
    /// impulse pin through; it reaches out 2.9 mm further on one side, as on the model.
    public static let palletBridge: FramePart = {
        let balance = axis(.balance), pivot = axis(.palletFork)
        let outline = FlatRegion.union([.disc(balance, 5.74), .disc(pivot, 1.2)])
        let holes = FlatRegion.union([
            .slot(from: balance, to: balance + SIMD2(2.9, 0.4), radius: 1.85),
            .disc(pivot, 0.5),
        ])
        let body = FlatRegion.subtracting(outline, holes)
        return FramePart("pallet bridge", [
            // The fork's lever (up to −0.97) passes under it: the underside is cut away over the
            // fork's pocket, up to −0.8 (measured).
            FramePart.Slab(.subtracting(body, MainPlate.forkPocket), from: -1.0, to: -0.8),
            FramePart.Slab(body, from: -0.8, to: -0.4),
        ])
    }()
}

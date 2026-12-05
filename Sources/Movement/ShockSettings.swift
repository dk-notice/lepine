import Foundation

/// The balance's shock settings (Incabloc on the 6497-2): at each end of the balance staff, a
/// steel setting pressed into the plate or the balance cock holds the hole jewel and the cap
/// jewel (`Jewels`), and a springy clip, the **lyre spring**, holds them in. A knock lets the
/// jewels give way and spring back instead of the staff's thin pivots breaking.
///
/// **Sources.** Measured from the GrabCAD model (parts 1 and 68 at the cock, 13 and 14 in the
/// plate). Each setting is drawn as stepped rings round the balance's axis, sized to the plate's
/// and cock's 1.22 mm holes (the model's are 1.25 mm, pressed into 1.22 mm holes). The lyre spring
/// is a stand-in: an open ring with a bar across, not the model's shape.
public enum ShockSettings {
    static var axis: SIMD2<Double> { Balance.axis }
    static func disc(_ radius: Double) -> FlatRegion { .disc(axis, radius) }
    static func ring(_ outer: Double, _ inner: Double) -> FlatRegion { .subtracting(disc(outer), disc(inner)) }

    /// In the balance cock, from just above the staff (0.65) to a rim standing 0.47 mm proud of
    /// the cock's back (1.25) round a cup (1.13 mm) where the cap jewel and spring sit.
    public static let upper = FramePart("upper shock setting", [
        FramePart.Slab(ring(1.2, 0.24), from: 0.67, to: 1.0),    // the pivot passes through
        FramePart.Slab(ring(1.2, 0.52), from: 1.0, to: 1.25),    // the hole jewel's seat
        FramePart.Slab(ring(2.0, 1.13), from: 1.25, to: 1.72),   // the rim round the cup
    ], metal: .steel)

    /// In the main plate's balance hole, from its dial side (−2.25) up to the staff (−1.65): a cup
    /// on the dial side for the cap jewel and spring, then the hole jewel's seat.
    public static let lower = FramePart("lower shock setting", [
        FramePart.Slab(ring(1.2, 0.98), from: -2.25, to: -2.06),
        FramePart.Slab(ring(1.2, 0.22), from: -2.06, to: -1.97),   // the pivot's end (−2.05) is in here
        FramePart.Slab(ring(1.2, 0.455), from: -1.97, to: -1.70),
        FramePart.Slab(ring(1.2, 0.35), from: -1.70, to: -1.65),
    ], metal: .steel)

    /// An open ring 0.15 mm wide reaching `radius` (open 0.3 mm wide towards +X), with a bar
    /// across that presses on the cap jewel, with a hole in its middle.
    static func lyre(radius r: Double) -> FlatRegion {
        .subtracting(.union([
            .subtracting(ring(r, r - 0.15), .polygon([axis + [r / 2, -0.15], axis + [r + 0.1, -0.15],
                                                      axis + [r + 0.1, 0.15], axis + [r / 2, 0.15]])),
            .polygon([axis + [-0.12, 0.1 - r], axis + [0.12, 0.1 - r], axis + [0.12, r - 0.1], axis + [-0.12, r - 0.1]]),
        ]), disc(0.2))
    }

    /// Above the upper cap jewel (1.45), in its 1.13 mm cup, and below the lower one (−2.15), in
    /// its 0.98 mm cup.
    public static let upperSpring = FramePart("upper lyre spring", [FramePart.Slab(lyre(radius: 1.0), from: 1.45, to: 1.52)],
                                              metal: .steel)
    public static let lowerSpring = FramePart("lower lyre spring", [FramePart.Slab(lyre(radius: 0.93), from: -2.22, to: -2.15)],
                                              metal: .steel)

    public static let parts = [upper, upperSpring, lower, lowerSpring]
}

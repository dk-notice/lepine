import Foundation

/// The hairspring: a flat spiral whose inner end is pinned to the balance's collet and whose
/// outer end is held still at the stud. As the balance swings, the inner end turns with it, so
/// the coils wind tighter one way and open out the other: the spring **breathes**.
///
/// The model (an Archimedean spiral whose winding follows the balance, then a bend out to a fixed
/// arc to the stud) and the shapes made in advance for the swing: `HairspringLayout`; this is
/// the 6497's (`Calibre.eta6497.hairspring`). The research brief (`reference/research/`)
/// suggests the model.
///
/// **Sources.** Measured from the GrabCAD model (part 37 in its VRML export, regulator pins and
/// stud parts 40 and 41): 0.05 mm wide, 0.25 mm high, coils 0.24 mm apart from 0.98 mm out to
/// 3.5 mm, the outer arc 3.96 mm from the balance's axis.
public enum Hairspring {
    /// Heights of the spring's faces (measured).
    public static let bottom = 0.3, top = 0.55
    /// Across the strip (measured).
    public static let width = 0.05

    /// Where the spiral starts: just outside the collet (0.9 mm) so the strip's inner edge meets it.
    static let innerRadius = 0.925
    /// Where the spiral ends and the bend out to the stud begins.
    static let spiralEndRadius = 3.52
    /// The fixed arc's radius and where it ends, in the plate's frame round the balance's axis:
    /// the stud at −61.6° (measured). The arc runs 62° back from the stud, so it starts just before
    /// the regulator pins at −121.9° (measured); the bend before it spans 30°.
    static let studRadius = 3.96
    static let studAngle = -61.6 * Double.pi / 180
    static let arcSpan = 62 * Double.pi / 180
    static let bendSpan = 30 * Double.pi / 180
    /// From one coil to the next (measured): (3.52 − 0.925) mm at 0.24 mm a turn is 10.8 turns.
    static let coilSpacing = 0.24

    // MARK: - The 6497's, through `HairspringLayout`

    public static func centerline(balanceAngle: Double) -> [SIMD2<Double>] {
        ETA6497.hairspring.centerline(balanceAngle: balanceAngle)
    }

    public static var shapeAngles: [Double] { ETA6497.hairspring.shapeAngles }

    public static func shapeIndex(for balanceAngle: Double) -> Int { ETA6497.hairspring.shapeIndex(for: balanceAngle) }
}

import Foundation

/// The hairspring: a flat spiral whose inner end is pinned to the balance's collet and whose
/// outer end is held still at the stud. As the balance swings, the inner end turns with it, so
/// the coils wind tighter one way and open out the other: the spring **breathes**.
///
/// **Model.** An Archimedean spiral (radius growing evenly with angle) between fixed inner and
/// outer radii. Swinging the balance by an angle turns the inner end by that angle and leaves
/// the outer end where it is, so the spiral gains or loses that much winding, spread evenly over
/// its coils. Beyond the spiral, the outer end bends out to a fixed arc that runs past the
/// regulator pins to the stud. The research brief (`reference/research/`) suggests this model.
///
/// **Drawn as shapes made in advance.** Meshes are built once (`CLAUDE.md`, "Architecture"), so
/// `shapeAngles` lists the balance angles a shape is built for and each frame draws the nearest
/// (`shapeIndex(for:)`; owner, 2026-12-04). The steps are 9.3° of the balance.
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
    /// How far round the spiral winds at rest, radians: (3.52 − 0.925) mm at 0.24 mm a turn is
    /// 10.8 turns (measured spacing).
    static let restWinding = 2 * Double.pi * (spiralEndRadius - innerRadius) / 0.24

    /// Points along the middle of the strip, from the collet to the stud, in the plate's frame
    /// relative to the balance's axis, with the balance swung `balanceAngle` from rest. No two
    /// points more than 3° apart round the axis.
    public static func centerline(balanceAngle: Double) -> [SIMD2<Double>] {
        let spiralEnd = studAngle - arcSpan - bendSpan
        let winding = restWinding - balanceAngle
        let step = 3 * Double.pi / 180
        func point(_ radius: Double, _ angle: Double) -> SIMD2<Double> { radius * SIMD2(cos(angle), sin(angle)) }

        let spiralSteps = Int((winding / step).rounded(.up))
        var points = (0...spiralSteps).map { i -> SIMD2<Double> in
            let f = Double(i) / Double(spiralSteps)
            return point(innerRadius + (spiralEndRadius - innerRadius) * f, spiralEnd - winding * (1 - f))
        }
        let bendSteps = Int((bendSpan / step).rounded(.up))
        points += (1...bendSteps).map { i in
            // Smoothstep from the spiral's radius to the arc's, so the bend leaves the spiral and
            // joins the arc without a kink.
            let f = Double(i) / Double(bendSteps), s = f * f * (3 - 2 * f)
            return point(spiralEndRadius + (studRadius - spiralEndRadius) * s, spiralEnd + bendSpan * f)
        }
        let arcSteps = Int((arcSpan / step).rounded(.up))
        points += (1...arcSteps).map { i in
            point(studRadius, studAngle - arcSpan + arcSpan * Double(i) / Double(arcSteps))
        }
        return points
    }

    /// The balance angles a shape is made for: 61, evenly across the full swing, one at rest.
    public static let shapeAngles: [Double] = (0...60).map { k in
        Escapement.balanceAmplitude * (Double(k) / 30 - 1)
    }

    /// The index in `shapeAngles` of the shape nearest `balanceAngle`.
    public static func shapeIndex(for balanceAngle: Double) -> Int {
        let k = ((balanceAngle / Escapement.balanceAmplitude + 1) * 30).rounded()
        return Int(min(max(k, 0), 60))
    }
}

import Foundation

/// A calibre's hairspring as numbers: the spiral's radii and spacing, where its outer end is held,
/// and the shapes made in advance for the balance's swing. The ETA 6497's, with its sources and
/// model: `Hairspring`.
///
/// **Model.** An Archimedean spiral (radius growing evenly with angle) between fixed inner and
/// outer radii. Swinging the balance by an angle turns the inner end by that angle and leaves
/// the outer end where it is, so the spiral gains or loses that much winding, spread evenly over
/// its coils. Beyond the spiral, the outer end bends out to a fixed arc that runs past the
/// regulator pins to the stud.
///
/// Angles round the balance's axis are in the frame the balance is placed in (`Placement`): the
/// main plate's for the 6497.
public struct HairspringLayout: Sendable {
    /// Heights of the spring's faces.
    public var bottom: Double, top: Double
    /// Across the strip.
    public var width: Double
    /// Where the spiral starts, and where it ends and the bend out to the stud begins.
    public var innerRadius: Double
    public var spiralEndRadius: Double
    /// From one coil to the next.
    public var coilSpacing: Double
    /// The fixed arc's radius and where it ends (the stud), and how far it runs back from there;
    /// the bend before it spans `bendSpan`.
    public var studRadius: Double
    public var studAngle: Double
    public var arcSpan: Double
    public var bendSpan: Double
    /// The balance's swing either side of center, which the shapes made in advance cover.
    public var amplitude: Double

    /// How far round the spiral winds at rest, radians.
    var restWinding: Double { 2 * Double.pi * (spiralEndRadius - innerRadius) / coilSpacing }

    /// Points along the middle of the strip, from the collet to the stud, relative to the
    /// balance's axis, with the balance swung `balanceAngle` from rest. No two points more than
    /// 3° apart round the axis.
    public func centerline(balanceAngle: Double) -> [SIMD2<Double>] {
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

    /// **Drawn as shapes made in advance.** Meshes are built once (`CLAUDE.md`, "Architecture"),
    /// so this lists the balance angles a shape is built for and each frame draws the nearest
    /// (`shapeIndex(for:)`; owner, 2026-12-04): 61, evenly across the full swing, one at rest.
    public var shapeAngles: [Double] {
        (0...60).map { k in amplitude * (Double(k) / 30 - 1) }
    }

    /// The index in `shapeAngles` of the shape nearest `balanceAngle`.
    public func shapeIndex(for balanceAngle: Double) -> Int {
        let k = ((balanceAngle / amplitude + 1) * 30).rounded()
        return Int(min(max(k, 0), 60))
    }
}

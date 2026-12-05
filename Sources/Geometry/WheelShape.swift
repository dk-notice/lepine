import Foundation
import Movement
import simd

/// The shape of a toothed watch wheel: its outline (teeth, rim, spokes, hub, arbor hole) and the
/// solid mesh made from it.
///
/// Teeth have the watchmaker's profile, not the involute of machine gears: above the pitch
/// circle each tooth is an ogive (a pointed arch of two circular arcs), below it the flanks run
/// straight towards the center. This is the shape the Swiss watch-industry standard NIHS 20-02
/// describes for wheels; the proportions below are a close approximation of it, not taken from
/// the standard's tables.
public enum WheelShape {
    /// Tooth thickness at the pitch circle, in modules (the rest of each pitch, π modules, is gap).
    /// Approximately the NIHS 20-02 value for wheels.
    static let toothThickness = 1.41
    /// Depth of the tooth below the pitch circle, in modules; deep enough to clear the tip of a
    /// meshing pinion leaf. Approximately NIHS 20-02.
    static let dedendum = 1.6
    /// Points along each side of a tooth's ogive, and the longest step along a circular edge.
    static let ogiveSegments = 8
    static let maxArcStep = 2.0 * Double.pi / 180

    public static func mesh(for spec: WheelSpec) -> Mesh {
        Extrusion.mesh(of: outline(for: spec), thickness: spec.thickness)
    }

    /// The ogive is drawn as two arcs whose radius equals the tooth's chord thickness, each
    /// centered on the opposite flank's pitch point, so they meet on the tooth's center line √3/2 ×
    /// that thickness above the chord between the pitch points (an equilateral "Gothic" arch).
    public static func addendum(for spec: WheelSpec) -> Double {
        let halfAngle = halfToothAngle(spec)
        return spec.pitchRadius * (cos(halfAngle) + 3.0.squareRoot() * sin(halfAngle)) - spec.pitchRadius
    }

    public static func rootRadius(for spec: WheelSpec) -> Double {
        spec.pitchRadius - dedendum * spec.module
    }

    /// Stops with a message if the spec's parts can't fit together, rather than building a mesh
    /// of invalid numbers that would draw nothing.
    public static func outline(for spec: WheelSpec) -> Outline {
        let rimInner = rootRadius(for: spec) - spec.rimWidth
        precondition(spec.toothCount >= 3 && spec.spokeCount >= 1, "wheel: too few teeth or spokes")
        precondition(spec.module > 0 && spec.thickness > 0 && spec.rimWidth > 0, "wheel: sizes must be positive")
        precondition(spec.arborHoleDiameter > 0 && spec.arborHoleDiameter < spec.hubDiameter,
                     "wheel: the arbor hole must fit inside the hub")
        precondition(spec.spokeWidth > 0 && spec.spokeWidth < spec.hubDiameter,
                     "wheel: spokes must be narrower than the hub")
        precondition(spec.hubDiameter / 2 < rimInner, "wheel: the hub must fit inside the rim")
        var holes = (0..<spec.spokeCount).map { window(after: $0, spec) }
        holes.append(circle(radius: spec.arborHoleDiameter / 2).reversed())
        return Outline(outer: toothedRim(spec), holes: holes)
    }

    /// Half the tooth's angular width at the pitch circle.
    private static func halfToothAngle(_ spec: WheelSpec) -> Double {
        toothThickness * spec.module / 2 / spec.pitchRadius
    }

    /// The outer boundary, counterclockwise: for each tooth, up one flank, over the ogive, down
    /// the other flank, then along the root circle to the next tooth.
    private static func toothedRim(_ spec: WheelSpec) -> [SIMD2<Double>] {
        let r = spec.pitchRadius, rootR = rootRadius(for: spec)
        let alpha = halfToothAngle(spec)
        let pitchAngle = 2 * Double.pi / Double(spec.toothCount)

        // One tooth centered on the +X axis. The right flank (below the axis) meets the pitch
        // circle at pR; its ogive arc is centered on the left flank's pitch point pL.
        let pR = SIMD2(r * cos(alpha), -r * sin(alpha))
        let pL = SIMD2(r * cos(alpha), r * sin(alpha))
        let radius = simd_distance(pL, pR)
        let tip = SIMD2(r * cos(alpha) + 3.0.squareRoot() * r * sin(alpha), 0)
        let startAngle = atan2(pR.y - pL.y, pR.x - pL.x), endAngle = atan2(tip.y - pL.y, tip.x - pL.x)
        let rightOgive = (1..<ogiveSegments).map { i -> SIMD2<Double> in
            let a = startAngle + (endAngle - startAngle) * Double(i) / Double(ogiveSegments)
            return pL + radius * SIMD2(cos(a), sin(a))
        }
        let leftOgive = rightOgive.reversed().map { SIMD2($0.x, -$0.y) }
        let tooth = [polar(rootR, -alpha), pR] + rightOgive + [tip] + leftOgive + [pL, polar(rootR, alpha)]

        let gap = pitchAngle - 2 * alpha
        let gapSteps = max(1, Int((gap / maxArcStep).rounded(.up)))
        let root = (1..<gapSteps).map { polar(rootR, alpha + gap * Double($0) / Double(gapSteps)) }

        let toothAndGap = tooth + root
        return (0..<spec.toothCount).flatMap { k in
            toothAndGap.map { rotate($0, by: pitchAngle * Double(k)) }
        }
    }

    /// The opening between spoke `j` and the next, clockwise (it is a hole). Bounded by the
    /// inside of the rim, the two spokes' straight sides and the hub. One spoke points along +Y.
    private static func window(after j: Int, _ spec: WheelSpec) -> [SIMD2<Double>] {
        let rimInner = rootRadius(for: spec) - spec.rimWidth
        let hub = spec.hubDiameter / 2
        let halfWidth = spec.spokeWidth / 2
        let spokeAngle = { (k: Int) in Double.pi / 2 + 2 * Double.pi * Double(k) / Double(spec.spokeCount) }

        // A spoke side, at the distance along the spoke where it meets a circle of radius `rr`.
        func side(ofSpoke k: Int, offset: Double, at rr: Double) -> SIMD2<Double> {
            let psi = spokeAngle(k)
            let along = (rr * rr - halfWidth * halfWidth).squareRoot()
            return along * SIMD2(cos(psi), sin(psi)) + offset * SIMD2(-sin(psi), cos(psi))
        }
        let a = side(ofSpoke: j, offset: halfWidth, at: hub)
        let b = side(ofSpoke: j, offset: halfWidth, at: rimInner)
        let c = side(ofSpoke: j + 1, offset: -halfWidth, at: rimInner)
        let d = side(ofSpoke: j + 1, offset: -halfWidth, at: hub)

        let counterclockwise = [a, b] + arc(rimInner, from: angle(b), to: angle(c), counterclockwise: true)
            + [c, d] + arc(hub, from: angle(d), to: angle(a), counterclockwise: false)
        return counterclockwise.reversed()
    }

    /// Points strictly between two angles on a circle, going the given way round.
    private static func arc(_ radius: Double, from start: Double, to end: Double,
                            counterclockwise: Bool) -> [SIMD2<Double>] {
        var sweep = (end - start).truncatingRemainder(dividingBy: 2 * Double.pi)
        if counterclockwise, sweep < 0 { sweep += 2 * Double.pi }
        if !counterclockwise, sweep > 0 { sweep -= 2 * Double.pi }
        let steps = max(1, Int((abs(sweep) / maxArcStep).rounded(.up)))
        return (1..<steps).map { polar(radius, start + sweep * Double($0) / Double(steps)) }
    }

    /// A full circle, counterclockwise.
    private static func circle(radius: Double) -> [SIMD2<Double>] {
        let steps = Int((2 * Double.pi / maxArcStep).rounded(.up))
        return (0..<steps).map { polar(radius, 2 * Double.pi * Double($0) / Double(steps)) }
    }

    private static func polar(_ radius: Double, _ angle: Double) -> SIMD2<Double> {
        SIMD2(radius * cos(angle), radius * sin(angle))
    }

    private static func angle(_ p: SIMD2<Double>) -> Double { atan2(p.y, p.x) }

    private static func rotate(_ p: SIMD2<Double>, by angle: Double) -> SIMD2<Double> {
        SIMD2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle))
    }
}

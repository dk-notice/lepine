import Foundation
import Movement
import simd

/// The shape of a toothed watch wheel or pinion: its outline (teeth, rim, spokes, hub, arbor
/// hole) and the solid mesh made from it.
///
/// Teeth have the watchmaker's profile, not the involute of machine gears: below the pitch
/// circle the flanks run straight towards the center; above it a wheel's tooth is an ogive (a
/// pointed arch of two circular arcs) and a pinion's leaf a half circle. This is the shape the
/// Swiss watch-industry standard NIHS 20-02 describes; the proportions below are a close
/// approximation of it, not taken from the standard's tables. The escape wheel's club teeth are
/// drawn from their measured profile instead (`ClubTooth`).
public enum WheelShape {
    /// Tooth thickness at the pitch circle, in modules (the rest of each pitch, π modules, is
    /// gap). Approximately NIHS 20-02: wide wheel teeth, narrow pinion leaves, so that a wheel's
    /// tooth (1.41) fits the gap between two leaves (π − 1.05 ≈ 2.09).
    static func toothThickness(_ form: WheelSpec.Form) -> Double {
        switch form {
        case .wheel: 1.41
        case .pinion: 1.05
        case .clubTooth: preconditionFailure("club teeth have a measured profile")
        }
    }
    /// Depth of the tooth below the pitch circle, in modules; deep enough to clear the tip of a
    /// meshing pinion leaf. Approximately NIHS 20-02.
    static let dedendum = 1.6
    /// Points along each side of a tooth's ogive, and the longest step along a circular edge.
    static let ogiveSegments = 8
    static let maxArcStep = 2.0 * Double.pi / 180

    public static func mesh(for spec: WheelSpec) -> Mesh {
        Extrusion.mesh(of: outline(for: spec), thickness: spec.thickness)
    }

    /// How far the tips stand above the pitch circle. A wheel's ogive is drawn as two arcs whose
    /// radius equals the tooth's chord thickness, each centered on the opposite flank's pitch
    /// point, so they meet on the tooth's center line √3/2 × that thickness above the chord
    /// between the pitch points (an equilateral "Gothic" arch). A pinion's half circle rises half
    /// the chord thickness above it.
    public static func addendum(for spec: WheelSpec) -> Double {
        if case .clubTooth(let tooth) = spec.form { return tooth.toe.radius - spec.pitchRadius }
        let halfAngle = halfToothAngle(spec)
        let rise = spec.form == .wheel ? 3.0.squareRoot() : 1
        return spec.pitchRadius * (cos(halfAngle) + rise * sin(halfAngle)) - spec.pitchRadius
    }

    public static func tipRadius(for spec: WheelSpec) -> Double {
        spec.pitchRadius + addendum(for: spec)
    }

    public static func rootRadius(for spec: WheelSpec) -> Double {
        if case .clubTooth(let tooth) = spec.form { return tooth.gulletBottom.radius }
        return spec.pitchRadius - dedendum * spec.module
    }

    /// Stops with a message if the spec's parts can't fit together, rather than building a mesh
    /// of invalid numbers that would draw nothing.
    /// A spec with no spokes is a solid disc, with only the arbor hole (if any).
    public static func outline(for spec: WheelSpec) -> Outline {
        precondition(spec.toothCount >= 3 && spec.spokeCount >= 0, "wheel: too few teeth")
        precondition(spec.module > 0 && spec.thickness > 0, "wheel: sizes must be positive")
        precondition(spec.arborHoleDiameter >= 0 && spec.arborHoleDiameter / 2 < rootRadius(for: spec),
                     "wheel: the arbor hole must fit inside the teeth")
        var holes: [[SIMD2<Double>]] = []
        if spec.spokeCount > 0 {
            let rimInner = rootRadius(for: spec) - spec.rimWidth
            precondition(spec.rimWidth > 0, "wheel: the rim must have a width")
            precondition(spec.arborHoleDiameter < spec.hubDiameter, "wheel: the arbor hole must fit inside the hub")
            precondition(spec.spokeWidth > 0 && spec.spokeWidth < spec.hubDiameter,
                         "wheel: spokes must be narrower than the hub")
            precondition(spec.hubDiameter / 2 < rimInner, "wheel: the hub must fit inside the rim")
            holes = (0..<spec.spokeCount).map { window(after: $0, spec) }
        }
        if spec.arborHoleDiameter > 0 {
            holes.append(Outline.circle(radius: spec.arborHoleDiameter / 2, maxStep: maxArcStep).reversed())
        }
        let rim: [SIMD2<Double>]
        if case .clubTooth(let tooth) = spec.form { rim = clubRim(tooth, count: spec.toothCount) } else { rim = toothedRim(spec) }
        return Outline(outer: rim, holes: holes)
    }

    /// Half the tooth's angular width at the pitch circle.
    private static func halfToothAngle(_ spec: WheelSpec) -> Double {
        toothThickness(spec.form) * spec.module / 2 / spec.pitchRadius
    }

    /// The outer boundary, counterclockwise: for each tooth, up one flank, over the tip, down the
    /// other flank, then along the root circle to the next tooth.
    private static func toothedRim(_ spec: WheelSpec) -> [SIMD2<Double>] {
        let r = spec.pitchRadius, rootR = rootRadius(for: spec)
        let alpha = halfToothAngle(spec)
        let pitchAngle = 2 * Double.pi / Double(spec.toothCount)

        // One tooth centered on the +X axis. The right flank (below the axis) meets the pitch
        // circle at pR, the left one at pL.
        let pR = SIMD2(r * cos(alpha), -r * sin(alpha))
        let pL = SIMD2(r * cos(alpha), r * sin(alpha))
        let tip = spec.form == .wheel ? ogive(from: pR, to: pL) : halfCircle(from: pR, to: pL)
        let tooth = [polar(rootR, -alpha)] + tip + [polar(rootR, alpha)]

        let gap = pitchAngle - 2 * alpha
        let gapSteps = max(1, Int((gap / maxArcStep).rounded(.up)))
        let root = (1..<gapSteps).map { polar(rootR, alpha + gap * Double($0) / Double(gapSteps)) }

        let toothAndGap = tooth + root
        return (0..<spec.toothCount).flatMap { k in
            toothAndGap.map { rotate($0, by: pitchAngle * Double(k)) }
        }
    }

    /// The escape wheel's outer boundary, counterclockwise: for each tooth its measured tip (foot,
    /// heel, toe, lip, back top, back foot), then the gullet, one circular arc through its deepest
    /// point to the next tooth's foot. Tooth 0's toe points along +X.
    private static func clubRim(_ tooth: ClubTooth, count: Int) -> [SIMD2<Double>] {
        let pitchAngle = 2 * Double.pi / Double(count)
        let place = { (p: ClubTooth.Point, turn: Double) in polar(p.radius, p.angle + turn) }
        return (0..<count).flatMap { k -> [SIMD2<Double>] in
            let turn = pitchAngle * Double(k)
            let tip = tooth.tip.map { place($0, turn) }
            let gullet = arc(through: place(tooth.backFoot, turn), place(tooth.gulletBottom, turn),
                             place(tooth.foot, turn + pitchAngle))
            return tip + gullet
        }
    }

    /// Points strictly between `start` and `end` on the circle through all three points, on the
    /// side that passes `middle` (which is included).
    private static func arc(through start: SIMD2<Double>, _ middle: SIMD2<Double>,
                            _ end: SIMD2<Double>) -> [SIMD2<Double>] {
        // The center is where the perpendicular bisectors of start–middle and middle–end meet.
        let a = middle - start, b = end - middle
        let ma = (start + middle) / 2, mb = (middle + end) / 2
        let t = simd_dot(mb - ma, b) / simd_dot(SIMD2(-a.y, a.x), b)
        let center = ma + t * SIMD2(-a.y, a.x)
        let radius = simd_distance(center, start)
        let angleOf = { (p: SIMD2<Double>) in atan2(p.y - center.y, p.x - center.x) }
        let counterclockwise = (a.x * b.y - a.y * b.x) > 0
        let first = arc(radius, from: angleOf(start), to: angleOf(middle), counterclockwise: counterclockwise)
        let second = arc(radius, from: angleOf(middle), to: angleOf(end), counterclockwise: counterclockwise)
        return first.map { center + $0 } + [middle] + second.map { center + $0 }
    }

    /// A wheel tooth's pointed tip, from pR to pL inclusive: each side an arc centered on the
    /// opposite flank's pitch point, meeting on the +X axis.
    private static func ogive(from pR: SIMD2<Double>, to pL: SIMD2<Double>) -> [SIMD2<Double>] {
        let radius = simd_distance(pL, pR)
        let tip = SIMD2(pR.x + 3.0.squareRoot() / 2 * radius, 0)
        let startAngle = atan2(pR.y - pL.y, pR.x - pL.x), endAngle = atan2(tip.y - pL.y, tip.x - pL.x)
        let right = (1..<ogiveSegments).map { i -> SIMD2<Double> in
            let a = startAngle + (endAngle - startAngle) * Double(i) / Double(ogiveSegments)
            return pL + radius * SIMD2(cos(a), sin(a))
        }
        let left = right.reversed().map { SIMD2($0.x, -$0.y) }
        return [pR] + right + [tip] + left + [pL]
    }

    /// A pinion leaf's rounded tip, from pR to pL inclusive: a half circle on the chord between
    /// them, its middle point on the +X axis.
    private static func halfCircle(from pR: SIMD2<Double>, to pL: SIMD2<Double>) -> [SIMD2<Double>] {
        let center = (pR + pL) / 2, radius = simd_distance(pL, pR) / 2
        let steps = 2 * ogiveSegments
        return (0...steps).map { i in
            let a = -Double.pi / 2 + Double.pi * Double(i) / Double(steps)
            return i == steps / 2 ? SIMD2(center.x + radius, 0) : center + radius * SIMD2(cos(a), sin(a))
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

    private static func polar(_ radius: Double, _ angle: Double) -> SIMD2<Double> {
        SIMD2(radius * cos(angle), radius * sin(angle))
    }

    private static func angle(_ p: SIMD2<Double>) -> Double { atan2(p.y, p.x) }

    private static func rotate(_ p: SIMD2<Double>, by angle: Double) -> SIMD2<Double> {
        SIMD2(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle))
    }
}

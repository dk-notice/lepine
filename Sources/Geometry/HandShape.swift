import Foundation
import Movement
import simd

/// The shape of a hand (`HandSpec`): its outline, pointing along +X from the axis at the origin,
/// and the solid mesh made from it.
///
/// The outline is traced as one loop rather than built as a union of shapes (hub disc, shaft,
/// ring, spear), since `Outline` has no union. It is symmetric about the X axis, so the lower
/// half is walked from the back of the hub to the tip, and mirrored for the upper half:
/// round the hub (and tail) to where the shaft leaves it, along the shaft to the ring, round
/// the ring's lower side to the spear, along the spear to the tip. The ring's inside and the hub's
/// hole are holes.
public enum HandShape {
    static let maxArcStep = WheelShape.maxArcStep

    public static func mesh(for spec: HandSpec) -> Mesh {
        Extrusion.mesh(of: outline(for: spec), thickness: spec.thickness)
    }

    public static func outline(for spec: HandSpec) -> Outline {
        precondition(spec.shaftWidth / 2 < spec.hubRadius && spec.holeRadius < spec.hubRadius,
                     "hand: the shaft and hole must fit the hub")
        precondition(spec.length > spec.hubRadius, "hand: the tip must reach past the hub")
        let lower = lowerHalf(spec)
        // The upper half: the lower one mirrored and walked back from the tip, without repeating
        // the two points on the axis (the tip and the back of the hub or tail).
        let upper = lower.dropFirst().dropLast().reversed().map { SIMD2($0.x, -$0.y) }
        var holes: [[SIMD2<Double>]] = []
        if let ring = spec.ring {
            holes.append(circle(center: [ring.center, 0], radius: ring.innerRadius).reversed())
        }
        if spec.holeRadius > 0 {
            holes.append(circle(center: .zero, radius: spec.holeRadius).reversed())
        }
        return Outline(outer: lower + upper, holes: holes)
    }

    /// From the point on the axis furthest back, counterclockwise along the lower side (y ≤ 0) to
    /// the tip, both ends included.
    private static func lowerHalf(_ spec: HandSpec) -> [SIMD2<Double>] {
        let hub = spec.hubRadius
        let shaftHalf = spec.shaftWidth / 2
        let shaftStart = SIMD2(((hub * hub) - shaftHalf * shaftHalf).squareRoot(), -shaftHalf)
        let shaftAngle = 2 * Double.pi - asin(shaftHalf / hub)
        let tip = SIMD2(spec.length, 0)

        var points: [SIMD2<Double>]
        if let tail = spec.tail {
            precondition(tail.width / 2 < hub, "hand: the tail must fit the hub")
            let half = tail.width / 2
            let end = SIMD2(-tail.length, 0)
            // The rounded end, the tail's lower edge, then round the hub.
            points = arc(center: end, radius: half, from: .pi, to: 1.5 * .pi, inclusive: true)
            let tailMeetsHub = Double.pi + asin(half / hub)
            points += arc(center: .zero, radius: hub, from: tailMeetsHub, to: shaftAngle, inclusive: true)
        } else {
            points = arc(center: .zero, radius: hub, from: .pi, to: shaftAngle, inclusive: true)
        }

        guard let ring = spec.ring else {
            return points + [tip]
        }
        let ringCenter = SIMD2(ring.center, 0)
        precondition(ring.innerRadius < ring.outerRadius && ring.center - ring.outerRadius > hub
                     && ring.center + ring.outerRadius < spec.length, "hand: the ring must fit")
        precondition(spec.shaftWidthAtRing / 2 < ring.outerRadius && spec.spearHalfWidth < ring.outerRadius,
                     "hand: the shaft and spear must meet the ring")
        // The shaft's lower edge runs from the hub towards (ring center, −half width at ring) and
        // stops where it first meets the ring; the spear's edge runs back from the tip towards
        // (ring center, −spear half width) and stops where it first meets the ring.
        let shaftEnd = firstCrossing(from: shaftStart, towards: SIMD2(ring.center, -spec.shaftWidthAtRing / 2),
                                     circle: ringCenter, radius: ring.outerRadius)
        let spearStart = firstCrossing(from: tip, towards: SIMD2(ring.center, -spec.spearHalfWidth),
                                       circle: ringCenter, radius: ring.outerRadius)
        let from = angle(shaftEnd - ringCenter), to = angle(spearStart - ringCenter)
        return points + [shaftEnd] + arc(center: ringCenter, radius: ring.outerRadius, from: from, to: to,
                                         inclusive: false) + [spearStart, tip]
    }

    /// Where the line from `start` towards `target` first meets the circle.
    private static func firstCrossing(from start: SIMD2<Double>, towards target: SIMD2<Double>,
                                      circle center: SIMD2<Double>, radius: Double) -> SIMD2<Double> {
        let d = simd_normalize(target - start), f = start - center
        // |f + t d|² = r², with |d| = 1: t² + 2 (f·d) t + |f|² − r² = 0; the smaller root.
        let b = simd_dot(f, d), c = simd_dot(f, f) - radius * radius
        let discriminant = b * b - c
        precondition(discriminant > 0, "hand: an edge misses the ring")
        return start + (-b - discriminant.squareRoot()) * d
    }

    /// Points counterclockwise from one angle to a larger one, in steps of at most `maxArcStep`;
    /// with or without the two end points.
    private static func arc(center: SIMD2<Double>, radius: Double, from start: Double, to end: Double,
                            inclusive: Bool) -> [SIMD2<Double>] {
        var sweep = end - start
        while sweep <= 0 { sweep += 2 * .pi }
        let steps = max(1, Int((sweep / maxArcStep).rounded(.up)))
        let range = inclusive ? Array(0...steps) : Array(1..<steps)
        return range.map { i in
            let a = start + sweep * Double(i) / Double(steps)
            return center + radius * SIMD2(cos(a), sin(a))
        }
    }

    private static func circle(center: SIMD2<Double>, radius: Double) -> [SIMD2<Double>] {
        Outline.circle(radius: radius, maxStep: maxArcStep).map { center + $0 }
    }

    private static func angle(_ p: SIMD2<Double>) -> Double { atan2(p.y, p.x) }
}

import Foundation
import simd
@testable import Geometry
@testable import Movement

/// Parts as flat outlines placed in the plate's frame, and how far two of them overlap: for the
/// suites that check moving parts by their true shapes (`EscapementClearanceTests`,
/// `BalanceClearanceTests`).
enum FlatOutlines {
    /// A part's flat outline placed in the plate's frame for `pose`: its outer boundary only, so a
    /// part with a hole (the balance's rim) counts as solid across it.
    static func placed(_ part: TrainPart, in pose: Watch.Pose) -> [SIMD2<Double>] {
        let local: [SIMD2<Double>]
        switch part.shape {
        case .toothed(let spec): local = WheelShape.outline(for: spec).outer
        case .round(let radius, _): local = Outline.circle(radius: radius, maxStep: WheelShape.maxArcStep)
        case .outline(let points): local = points
        case .hand(let spec): local = HandShape.outline(for: spec).outer
        }
        let angle = pose.angle(of: part.arbor) + part.mountingAngle
        let axis = Watch.axis(of: part.arbor)
        return local.map { axis + SIMD2($0.x * cos(angle) - $0.y * sin(angle), $0.x * sin(angle) + $0.y * cos(angle)) }
    }

    /// How deep any corner of either shape lies inside the other, mm; zero if none does.
    static func penetration(_ a: [SIMD2<Double>], _ b: [SIMD2<Double>]) -> Double {
        func depth(of points: [SIMD2<Double>], into shape: [SIMD2<Double>]) -> Double {
            points.filter { contains(shape, $0) }.map { distance($0, toBoundaryOf: shape) }.max() ?? 0
        }
        return max(depth(of: a, into: b), depth(of: b, into: a))
    }

    static func contains(_ shape: [SIMD2<Double>], _ p: SIMD2<Double>) -> Bool {
        var inside = false
        for i in shape.indices {
            let a = shape[i], b = shape[(i + 1) % shape.count]
            if (a.y > p.y) != (b.y > p.y), p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y) {
                inside.toggle()
            }
        }
        return inside
    }

    /// Points covering a flat shape: its corners, points along its edges and a grid inside, all
    /// `spacing` apart at most.
    static func filled(_ shape: [SIMD2<Double>], spacing: Double) -> [SIMD2<Double>] {
        var points: [SIMD2<Double>] = []
        for i in shape.indices {
            let a = shape[i], b = shape[(i + 1) % shape.count]
            let steps = max(1, Int((simd_distance(a, b) / spacing).rounded(.up)))
            points += (0..<steps).map { a + (b - a) * Double($0) / Double(steps) }
        }
        let lo = shape.reduce(shape[0]) { simd_min($0, $1) }, hi = shape.reduce(shape[0]) { simd_max($0, $1) }
        for x in stride(from: lo.x, through: hi.x, by: spacing) {
            for y in stride(from: lo.y, through: hi.y, by: spacing) where contains(shape, [x, y]) {
                points.append([x, y])
            }
        }
        return points
    }

    static func distance(_ p: SIMD2<Double>, toBoundaryOf shape: [SIMD2<Double>]) -> Double {
        shape.indices.map { i in
            let a = shape[i], b = shape[(i + 1) % shape.count]
            let t = min(max(simd_dot(p - a, b - a) / simd_length_squared(b - a), 0), 1)
            return simd_distance(p, a + t * (b - a))
        }.min()!
    }

    /// The deepest any part on `arbor` cuts into any part on `other` at the same height, at
    /// any of `times`, by true outlines, and where.
    static func worstOverlap(between arbor: Arbor, and other: Arbor, at times: [WatchTime]) -> (depth: Double, what: String) {
        let pairs = Watch.parts.filter { $0.arbor == arbor }.flatMap { a in
            Watch.parts.filter { b in b.arbor == other && a.bottom < b.top && b.bottom < a.top }.map { (a, $0) }
        }
        var worst = (depth: 0.0, what: "")
        for time in times {
            let pose = Watch.pose(at: time)
            for (a, b) in pairs {
                let depth = penetration(placed(a, in: pose), placed(b, in: pose))
                if depth > worst.depth { worst = (depth, "\(a.name) in \(b.name) at \(time.secondsSinceMidnight)") }
            }
        }
        return worst
    }
}

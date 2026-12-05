import Foundation

/// A flat area in the plate's plane, built from circles and polygons by joining, overlapping
/// and cutting: a plate or bridge seen from above at one height (`FramePart`). Plain shapes
/// combined this way describe a bridge in a few measured numbers (a corner, a hole's radius)
/// rather than a traced outline, and answer "is this point inside" exactly, which the clearance
/// tests use. Geometry turns one into an outline (`RegionContour`).
///
/// The signed distance (`distance(to:)`) is negative inside and positive outside. For a circle
/// or polygon it is exact; joining takes the smaller of two distances and overlapping the larger,
/// which keeps the sign right and the zero exactly on the boundary, but can underestimate how far
/// away the boundary is (Inigo Quilez, "2D distance functions" and "smooth minimum" notes).
public indirect enum FlatRegion: Sendable {
    case circle(center: SIMD2<Double>, radius: Double)
    /// Corners in order round the boundary, either way round; the edges must not cross.
    case polygon([SIMD2<Double>])
    case union([FlatRegion])
    case intersection([FlatRegion])
    /// The first region with the second cut out of it.
    case subtracting(FlatRegion, FlatRegion)

    public func contains(_ p: SIMD2<Double>) -> Bool { distance(to: p) < 0 }

    public func distance(to p: SIMD2<Double>) -> Double {
        switch self {
        case .circle(let center, let radius):
            return ((p - center) * (p - center)).sum().squareRoot() - radius
        case .polygon(let corners):
            return Self.polygonDistance(corners, p)
        case .union(let parts):
            return parts.map { $0.distance(to: p) }.min() ?? .infinity
        case .intersection(let parts):
            return parts.map { $0.distance(to: p) }.max() ?? -.infinity
        case .subtracting(let kept, let cut):
            return max(kept.distance(to: p), -cut.distance(to: p))
        }
    }

    /// A box that holds the region: (lower-left, upper-right) corners.
    public var bounds: (min: SIMD2<Double>, max: SIMD2<Double>) {
        switch self {
        case .circle(let center, let radius):
            return (center - radius, center + radius)
        case .polygon(let corners):
            return (corners.reduce(corners[0]) { pointwiseMin($0, $1) }, corners.reduce(corners[0]) { pointwiseMax($0, $1) })
        case .union(let parts):
            let boxes = parts.map(\.bounds)
            return (boxes.map(\.min).reduce(boxes[0].min) { pointwiseMin($0, $1) },
                    boxes.map(\.max).reduce(boxes[0].max) { pointwiseMax($0, $1) })
        case .intersection(let parts):
            let boxes = parts.map(\.bounds)
            return (boxes.map(\.min).reduce(boxes[0].min) { pointwiseMax($0, $1) },
                    boxes.map(\.max).reduce(boxes[0].max) { pointwiseMin($0, $1) })
        case .subtracting(let kept, _):
            return kept.bounds
        }
    }

    /// The distance to the nearest edge, negative inside (even-odd rule, so the corners' order
    /// doesn't matter).
    private static func polygonDistance(_ corners: [SIMD2<Double>], _ p: SIMD2<Double>) -> Double {
        var nearest = Double.infinity
        var inside = false
        var j = corners.count - 1
        for i in corners.indices {
            let a = corners[j], b = corners[i]
            let edge = b - a, toP = p - a
            let t = max(0, min(1, (toP * edge).sum() / (edge * edge).sum()))
            let off = toP - t * edge
            nearest = min(nearest, (off * off).sum())
            if (a.y > p.y) != (b.y > p.y), p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x) {
                inside.toggle()
            }
            j = i
        }
        return inside ? -nearest.squareRoot() : nearest.squareRoot()
    }
}

extension FlatRegion {
    /// The filled circle of `radius` round `center`.
    public static func disc(_ center: SIMD2<Double>, _ radius: Double) -> FlatRegion {
        .circle(center: center, radius: radius)
    }

    /// A slot with round ends: every point within `radius` of the segment from `a` to `b`.
    public static func slot(from a: SIMD2<Double>, to b: SIMD2<Double>, radius: Double) -> FlatRegion {
        let d = b - a
        let n = SIMD2(-d.y, d.x) / (d * d).sum().squareRoot() * radius
        return .union([.disc(a, radius), .disc(b, radius), .polygon([a + n, b + n, b - n, a - n])])
    }
}

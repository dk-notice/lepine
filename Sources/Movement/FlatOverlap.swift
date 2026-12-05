import simd

/// Whether two flat shapes, each given by its corners in order round its boundary, overlap: an
/// edge of one crosses an edge of the other, or one lies wholly inside the other. Used to find how
/// far the escape wheel can turn before a tooth meets a pallet stone (`Escapement`). Touching
/// edges count as overlapping or not by rounding; callers search for contact, so that is fine.
enum FlatOverlap {
    static func overlap(_ a: [SIMD2<Double>], _ b: [SIMD2<Double>]) -> Bool {
        // Most pairs (a tooth on the far side of the wheel) are nowhere near: their bounding
        // boxes don't meet, which is quick to see.
        let (aLow, aHigh) = bounds(a), (bLow, bHigh) = bounds(b)
        if any(aHigh .< bLow) || any(bHigh .< aLow) { return false }
        for i in a.indices {
            let a0 = a[i], a1 = a[(i + 1) % a.count]
            for j in b.indices where segmentsCross(a0, a1, b[j], b[(j + 1) % b.count]) {
                return true
            }
        }
        return contains(a, b[0]) || contains(b, a[0])
    }

    private static func bounds(_ shape: [SIMD2<Double>]) -> (SIMD2<Double>, SIMD2<Double>) {
        shape.dropFirst().reduce((shape[0], shape[0])) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
    }

    /// The two segments cross at a point inside both.
    private static func segmentsCross(_ p1: SIMD2<Double>, _ p2: SIMD2<Double>,
                                      _ q1: SIMD2<Double>, _ q2: SIMD2<Double>) -> Bool {
        let d1 = side(q1, q2, p1), d2 = side(q1, q2, p2)
        let d3 = side(p1, p2, q1), d4 = side(p1, p2, q2)
        return (d1 > 0) != (d2 > 0) && (d3 > 0) != (d4 > 0)
    }

    /// Positive when `p` lies to the left of the line from `a` to `b`.
    private static func side(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ p: SIMD2<Double>) -> Double {
        (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
    }

    /// Even-odd rule: a ray from the point crosses the boundary an odd number of times.
    private static func contains(_ shape: [SIMD2<Double>], _ p: SIMD2<Double>) -> Bool {
        var inside = false
        for i in shape.indices {
            let a = shape[i], b = shape[(i + 1) % shape.count]
            if (a.y > p.y) != (b.y > p.y), p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y) {
                inside.toggle()
            }
        }
        return inside
    }
}

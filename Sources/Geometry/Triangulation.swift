import simd

/// Fills a flat outline (with holes) with triangles.
///
/// Ear clipping, after David Eberly, "Triangulation by Ear Clipping" (Geometric Tools): each hole
/// is first joined to the outer boundary by a "bridge", a cut walked once in each direction, which
/// leaves one loop with no holes. Then, repeatedly, a corner whose triangle holds no other point
/// (an "ear") is cut off until one triangle is left. Slow (roughly n² for n points), which is fine
/// for meshes built once at start-up.
enum Triangulation {
    /// The outline's points (outer boundary first, then each hole, in loop order) and its
    /// triangles as index triples into them, counterclockwise.
    static func triangulate(_ outline: Outline) -> (points: [SIMD2<Double>], triangles: [SIMD3<Int>]) {
        var points = outline.outer
        var loop = Array(points.indices)
        var holeLoops: [[Int]] = []
        for hole in outline.holes {
            holeLoops.append(Array(points.count..<points.count + hole.count))
            points += hole
        }
        // Bridge the holes rightmost-first, so each bridge runs to the right, away from the
        // holes still waiting, and can't cross them.
        holeLoops.sort { maxX($0, points) > maxX($1, points) }
        for (n, hole) in holeLoops.enumerated() {
            loop = bridge(hole, into: loop, avoiding: Array(holeLoops[(n + 1)...]), points)
        }
        return (points, clipEars(loop, points))
    }

    private static func maxX(_ loop: [Int], _ points: [SIMD2<Double>]) -> Double {
        loop.map { points[$0].x }.max() ?? -.infinity
    }

    /// Joins `hole` to `loop` through the hole's rightmost point and the nearest loop point that
    /// can be reached in a straight line without crossing any edge.
    private static func bridge(_ hole: [Int], into loop: [Int], avoiding laterHoles: [[Int]],
                               _ points: [SIMD2<Double>]) -> [Int] {
        let m = hole.indices.max { points[hole[$0]].x < points[hole[$1]].x }!
        let start = points[hole[m]]
        let edges = loopEdges(loop) + loopEdges(hole) + laterHoles.flatMap(loopEdges)
        let candidates = loop.indices
            .filter { points[loop[$0]].x >= start.x }
            .sorted { simd_length_squared(points[loop[$0]] - start) < simd_length_squared(points[loop[$1]] - start) }
        // An earlier bridge's end points are in the loop twice, each copy owning one side of that
        // bridge. Only the copy whose corner opens towards the hole may be used; the other would
        // fold the loop over itself.
        guard let p = candidates.first(where: { k in
            let end = points[loop[k]]
            return cornerOpens(at: k, towards: start, loop, points)
                && !edges.contains { edge in crossesProperly(start, end, points[edge.0], points[edge.1]) }
        }) else {
            preconditionFailure("Triangulation: no bridge from a hole to the outline")
        }
        // loop[...p], hole from m all the way round back to m, then loop[p...] again.
        let holeFromM = Array(hole[m...] + hole[...m])
        return Array(loop[...p]) + holeFromM + Array(loop[p...])
    }

    /// Whether the direction from loop point `k` to `target` points into the material at that
    /// corner: counterclockwise from the outgoing edge round to the incoming one, the material
    /// being on the left of the counterclockwise loop.
    private static func cornerOpens(at k: Int, towards target: SIMD2<Double>, _ loop: [Int],
                                    _ points: [SIMD2<Double>]) -> Bool {
        let n = loop.count
        let p = points[loop[k]]
        let toPrevious = points[loop[(k + n - 1) % n]] - p, toNext = points[loop[(k + 1) % n]] - p
        let d = target - p
        if cross(toNext, toPrevious) > 0 {  // convex corner: the wedge between the two edges
            return cross(toNext, d) > 0 && cross(d, toPrevious) > 0
        }
        // Reflex corner: everywhere except the outside wedge between the edges.
        return !(cross(toPrevious, d) >= 0 && cross(d, toNext) >= 0)
    }

    private static func loopEdges(_ loop: [Int]) -> [(Int, Int)] {
        loop.indices.map { (loop[$0], loop[($0 + 1) % loop.count]) }
    }

    private static func clipEars(_ loop: [Int], _ points: [SIMD2<Double>]) -> [SIMD3<Int>] {
        var remaining = loop
        var triangles: [SIMD3<Int>] = []
        var k = 0
        var sinceLastEar = 0
        while remaining.count > 3 {
            let n = remaining.count
            k %= n
            let (i0, i1, i2) = (remaining[(k + n - 1) % n], remaining[k], remaining[(k + 1) % n])
            if isEar(i0, i1, i2, remaining, points) {
                triangles.append(SIMD3(i0, i1, i2))
                remaining.remove(at: k)
                sinceLastEar = 0
            } else if sinceLastEar > n {
                // A full lap without an ear happens only with points in a straight line. Drop the
                // corner that is closest to flat: its triangle is a sliver, never one that folds
                // back over the shape. The tests flag any sliver.
                k = remaining.indices.min { flatness($0, remaining, points) < flatness($1, remaining, points) }!
                let m = remaining.count
                triangles.append(SIMD3(remaining[(k + m - 1) % m], remaining[k], remaining[(k + 1) % m]))
                remaining.remove(at: k)
                sinceLastEar = 0
            } else {
                k += 1
                sinceLastEar += 1
            }
        }
        triangles.append(SIMD3(remaining[0], remaining[1], remaining[2]))
        return triangles
    }

    /// How far corner `k` is from a straight line: the size of its triangle's area.
    private static func flatness(_ k: Int, _ loop: [Int], _ points: [SIMD2<Double>]) -> Double {
        let n = loop.count
        let (a, b, c) = (points[loop[(k + n - 1) % n]], points[loop[k]], points[loop[(k + 1) % n]])
        return abs(cross(b - a, c - b))
    }

    private static func isEar(_ i0: Int, _ i1: Int, _ i2: Int, _ loop: [Int],
                              _ points: [SIMD2<Double>]) -> Bool {
        let (a, b, c) = (points[i0], points[i1], points[i2])
        guard cross(b - a, c - b) > 1e-14 else { return false }  // not a convex corner
        for i in loop {
            let p = points[i]
            // A bridge visits its two end points twice: those copies are the corners themselves.
            if p == a || p == b || p == c { continue }
            if contains(a, b, c, p) { return false }
        }
        return true
    }

    /// Whether `p` lies inside the counterclockwise triangle or on its edges.
    private static func contains(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>,
                                 _ p: SIMD2<Double>) -> Bool {
        cross(b - a, p - a) >= -1e-14 && cross(c - b, p - b) >= -1e-14 && cross(a - c, p - c) >= -1e-14
    }

    /// Whether segments pq and rs cross at a point inside both (touching at an end point doesn't
    /// count).
    private static func crossesProperly(_ p: SIMD2<Double>, _ q: SIMD2<Double>,
                                        _ r: SIMD2<Double>, _ s: SIMD2<Double>) -> Bool {
        if p == r || p == s || q == r || q == s { return false }
        let d1 = cross(q - p, r - p), d2 = cross(q - p, s - p)
        let d3 = cross(s - r, p - r), d4 = cross(s - r, q - r)
        return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))
    }

    static func cross(_ u: SIMD2<Double>, _ v: SIMD2<Double>) -> Double {
        u.x * v.y - u.y * v.x
    }
}

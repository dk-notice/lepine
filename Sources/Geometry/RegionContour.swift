import Movement
import simd

/// Turns a flat region (`FlatRegion`) into outlines: its boundary found on a fine grid by
/// **marching squares**, the standard way to trace where a function of the plane crosses zero
/// (the 2D form of Lorensen and Cline's marching cubes, 1987). Each grid cell whose corners
/// disagree about being inside gets a short segment, placed by interpolating the region's signed
/// distance along the cell's edges; the segments join into closed loops, which are then thinned
/// (Douglas–Peucker) and sorted into outer boundaries and holes.
///
/// Corners where two shapes meet come out rounded by about one grid step (`step`, 0.02 mm), too
/// small to see. A region far from its boundary is skipped a block at a time: the signed distance
/// never overstates how far the boundary is, so a block whose center is further from it than the
/// block's half-diagonal holds none of it.
public enum RegionContour {
    /// Grid step, millimeters.
    public static let step = 0.02
    /// Points closer than this to the straight line between their neighbors are dropped.
    static let tolerance = 0.002
    /// Cells per side of a block tested at once for being clear of the boundary.
    static let block = 16

    public static func outlines(of region: FlatRegion) -> [Outline] {
        let loops = traceLoops(region).map(thinned)
        var outers = loops.filter { Outline.signedArea($0) > 0 }.map { Outline(outer: $0) }
        // Each hole belongs to the smallest outer boundary around it.
        for hole in loops where Outline.signedArea(hole) < 0 {
            let owners = outers.indices.filter { encloses(outers[$0].outer, hole[0]) }
            let owner = owners.min { Outline.signedArea(outers[$0].outer) < Outline.signedArea(outers[$1].outer) }
            precondition(owner != nil, "a hole with no outer boundary round it")
            outers[owner!].holes.append(hole)
        }
        return outers
    }

    // MARK: - Marching squares

    /// Closed loops with the region on their left: outer boundaries counterclockwise, holes
    /// clockwise (`Outline`).
    static func traceLoops(_ region: FlatRegion) -> [[SIMD2<Double>]] {
        let (lo, hi) = region.bounds
        let origin = lo - 2 * step
        let nx = Int(((hi.x - lo.x) / step).rounded(.up)) + 4
        let ny = Int(((hi.y - lo.y) / step).rounded(.up)) + 4
        func point(_ i: Int, _ j: Int) -> SIMD2<Double> { origin + SIMD2(Double(i), Double(j)) * step }

        var values = [Double](repeating: .nan, count: (nx + 1) * (ny + 1))
        func value(_ i: Int, _ j: Int) -> Double {
            let k = j * (nx + 1) + i
            if values[k].isNaN { values[k] = region.distance(to: point(i, j)) }
            return values[k]
        }

        // An edge crossing is named by its lower-left grid point and direction (0 along x,
        // 1 along y); each crossing starts exactly one segment and ends exactly one.
        func edgeKey(_ i: Int, _ j: Int, _ dir: Int) -> Int { (j * (nx + 1) + i) * 2 + dir }
        var crossing: [Int: SIMD2<Double>] = [:]
        var next: [Int: Int] = [:]
        func cross(_ i: Int, _ j: Int, _ dir: Int) -> Int {
            let key = edgeKey(i, j, dir)
            if crossing[key] == nil {
                let (i2, j2) = dir == 0 ? (i + 1, j) : (i, j + 1)
                let a = value(i, j), b = value(i2, j2)
                crossing[key] = point(i, j) + (point(i2, j2) - point(i, j)) * (a / (a - b))
            }
            return key
        }

        let halfDiagonal = Double(block) * step * 0.5 * 2.0.squareRoot()
        for bj in stride(from: 0, to: ny, by: block) {
            for bi in stride(from: 0, to: nx, by: block) {
                let center = point(bi, bj) + Double(block) * step / 2
                if abs(region.distance(to: center)) > halfDiagonal { continue }
                for j in bj..<min(bj + block, ny) {
                    for i in bi..<min(bi + block, nx) {
                        let center = { region.distance(to: point(i, j) + step / 2) }
                        for (from, to) in segments(i, j, value, center, cross) { next[from] = to }
                    }
                }
            }
        }

        var loops: [[SIMD2<Double>]] = []
        // Each loop starts at its smallest edge key (lowest row, then leftmost), never at a
        // dictionary's first key: Swift seeds hashing afresh in each process, and thinning works
        // out from the start, so a start taken from hash order changed the outlines (and the
        // rendered edge pixels) from run to run.
        var unvisited = next
        for start in next.keys.sorted() where unvisited[start] != nil {
            var loop: [SIMD2<Double>] = []
            var key = start
            while let following = unvisited.removeValue(forKey: key) {
                loop.append(crossing[key]!)
                key = following
            }
            precondition(key == start, "a boundary that doesn't close")
            if loop.count >= 3 { loops.append(loop) }
        }
        return loops
    }

    /// The segments in cell (i, j), each from one edge crossing to another, inside on the left.
    /// Corners are numbered counterclockwise from the lower left; edges likewise from the bottom.
    private static func segments(_ i: Int, _ j: Int, _ value: (Int, Int) -> Double, _ center: () -> Double,
                                 _ cross: (Int, Int, Int) -> Int) -> [(Int, Int)] {
        let corner = [value(i, j), value(i + 1, j), value(i + 1, j + 1), value(i, j + 1)]
        let inside = corner.map { $0 < 0 }
        var mask = 0
        for k in 0..<4 where inside[k] { mask |= 1 << k }
        if mask == 0 || mask == 15 { return [] }
        func edge(_ k: Int) -> Int {
            switch k {
            case 0: cross(i, j, 0)
            case 1: cross(i + 1, j, 1)
            case 2: cross(i, j + 1, 0)
            default: cross(i, j, 1)
            }
        }
        // Edge k joins corner k to corner k+1. Going counterclockwise round the cell, an "exit"
        // edge goes from an inside corner to an outside one, an "entry" edge the other way. A
        // segment from an exit to an entry has the inside on its left.
        let exits = (0..<4).filter { inside[$0] && !inside[($0 + 1) % 4] }
        let entries = (0..<4).filter { !inside[$0] && inside[($0 + 1) % 4] }
        if exits.count == 1 {
            return [(edge(exits[0]), edge(entries[0]))]
        }
        // A saddle (only opposite corners inside): the region at the cell's center decides. Inside, the two
        // inside corners are joined through it and each segment cuts off an outside corner
        // (exit k to entry k+1); outside, each segment cuts off an inside corner (exit k to entry
        // k−1).
        let centerInside = center() < 0
        return exits.map { exit in
            (edge(exit), edge((exit + (centerInside ? 1 : 3)) % 4))
        }
    }

    // MARK: - Thinning and nesting

    /// Douglas–Peucker on a closed loop: split it at its first point and the point furthest from
    /// it, thin each half, and join them.
    static func thinned(_ loop: [SIMD2<Double>]) -> [SIMD2<Double>] {
        let far = loop.indices.max { simd_distance(loop[$0], loop[0]) < simd_distance(loop[$1], loop[0]) }!
        let first = thin(Array(loop[0...far])), second = thin(Array(loop[far...]) + [loop[0]])
        return Array(first.dropLast()) + Array(second.dropLast())
    }

    private static func thin(_ run: [SIMD2<Double>]) -> [SIMD2<Double>] {
        guard run.count > 2 else { return run }
        let a = run.first!, b = run.last!
        let d = b - a, length = simd_length(d)
        var worst = 0.0, at = 0
        for k in 1..<run.count - 1 {
            let off = length > 0 ? abs(d.x * (run[k].y - a.y) - d.y * (run[k].x - a.x)) / length : simd_distance(run[k], a)
            if off > worst { worst = off; at = k }
        }
        if worst < tolerance { return [a, b] }
        return Array(thin(Array(run[0...at])).dropLast()) + thin(Array(run[at...]))
    }

    private static func encloses(_ loop: [SIMD2<Double>], _ p: SIMD2<Double>) -> Bool {
        var inside = false
        var j = loop.count - 1
        for i in loop.indices {
            let a = loop[j], b = loop[i]
            if (a.y > p.y) != (b.y > p.y), p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x) { inside.toggle() }
            j = i
        }
        return inside
    }
}

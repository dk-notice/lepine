import Foundation
import Movement
import simd

/// The mesh of a turned frame part (`FramePart.Turning`): its cross-section, the outline of its
/// stacked rings in radius and height, spun round its axis as a lathe would cut it. Each edge of
/// the cross-section sweeps one band: a flat ring where it runs across, a cylinder where it runs
/// up or down. Neighboring bands put their vertices at the very same positions, so the surface is
/// closed, and nothing lies inside it.
enum TurnedShape {
    /// Largest gap allowed between the true circle and its straight segments, millimeters: the
    /// tolerance `RegionContour` thins its outlines to.
    static let tolerance = 0.002

    static func mesh(for turning: FramePart.Turning) -> Mesh {
        let section = crossSection(turning.rings)
        let largest = turning.rings.map(\.outer).max()!
        let count = segmentCount(radius: largest)
        let angles = (0...count).map { 2 * Double.pi * Double($0 % count) / Double(count) }
        let directions = angles.map { SIMD2(cos($0), sin($0)) }
        func position(_ point: SIMD2<Double>, _ k: Int) -> SIMD3<Float> {
            let flat = turning.axis + point.x * directions[k]
            return SIMD3(Float(flat.x), Float(flat.y), Float(point.y))
        }

        var mesh = Mesh()
        for i in section.indices {
            let a = section[i], b = section[(i + 1) % section.count]
            if a.x == 0 && b.x == 0 { continue }  // along the axis: sweeps nothing
            // The cross-section runs with the material on its left (counterclockwise in radius
            // and height), so the outward normal is to the right of each edge.
            let d = simd_normalize(b - a)
            let outward = SIMD2(d.y, -d.x)
            for k in 0..<count {
                func vertex(_ p: SIMD2<Double>, _ k: Int) -> UInt32 {
                    let n = outward.x * directions[k]
                    return mesh.addVertex(position(p, k), normal: SIMD3(Float(n.x), Float(n.y), Float(outward.y)))
                }
                let a0 = vertex(a, k), a1 = vertex(a, k + 1), b0 = vertex(b, k), b1 = vertex(b, k + 1)
                // An end on the axis is one point: that half of the quad is no triangle.
                if a.x > 0 { addFacingOutwards(a0, b0, a1, outward: outward, k: k, directions: directions, to: &mesh) }
                if b.x > 0 { addFacingOutwards(a1, b0, b1, outward: outward, k: k, directions: directions, to: &mesh) }
            }
        }
        return mesh
    }

    /// The outline of the stacked rings in (radius, height), counterclockwise: up the outside,
    /// across the top, down the hole (or the axis), across the bottom. Corners where nothing
    /// changes direction are kept; they are harmless.
    static func crossSection(_ rings: [FramePart.Turning.Ring]) -> [SIMD2<Double>] {
        var outside: [SIMD2<Double>] = [], inside: [SIMD2<Double>] = []
        for ring in rings {
            outside += [SIMD2(ring.outer, ring.bottom), SIMD2(ring.outer, ring.top)]
            inside += [SIMD2(ring.inner, ring.bottom), SIMD2(ring.inner, ring.top)]
        }
        var points = outside + inside.reversed()
        // Steps make repeated points (a ring's top corner is the next one's bottom corner when
        // the radius doesn't change); drop them, so every edge has a length.
        points = points.enumerated().filter { i, p in p != points[(i + 1) % points.count] }.map(\.element)
        return points
    }

    /// Segments round the circle so a straight segment strays at most `tolerance` from the
    /// circle of `radius`, at least 24, a multiple of 4.
    static func segmentCount(radius: Double) -> Int {
        let step = 2 * acos(max(-1, 1 - tolerance / radius))
        let count = max(24, Int((2 * Double.pi / step).rounded(.up)))
        return (count + 3) / 4 * 4
    }

    /// Adds a triangle wound counterclockwise seen from outside, whichever order its corners came in.
    private static func addFacingOutwards(_ p: UInt32, _ q: UInt32, _ r: UInt32, outward: SIMD2<Double>, k: Int,
                                          directions: [SIMD2<Double>], to mesh: inout Mesh) {
        let (pp, qp, rp) = (mesh.positions[Int(p)], mesh.positions[Int(q)], mesh.positions[Int(r)])
        let middle = (directions[k] + directions[k + 1]) / 2
        let normal = SIMD3(Float(outward.x * middle.x), Float(outward.x * middle.y), Float(outward.y))
        if simd_dot(simd_cross(qp - pp, rp - pp), normal) >= 0 {
            mesh.addTriangle(p, q, r)
        } else {
            mesh.addTriangle(p, r, q)
        }
    }
}

import Foundation
import Movement
import simd

/// The hairspring's mesh for one balance angle: a thin strip swept along the spring's centerline
/// (`HairspringLayout.centerline(balanceAngle:)`), in the hairspring's frame round the balance's axis, its
/// faces at ±height/2.
///
/// Built directly as a strip rather than through `Extrusion`: as one outline the spiral would be
/// some 2,800 points, and ear clipping (`Triangulation`) takes time in proportion to the square
/// of that, for each of the 61 shapes. Along a strip the triangles are simply the quads between
/// its two edges.
public enum HairspringShape {
    public static func mesh(_ layout: HairspringLayout, balanceAngle: Double) -> Mesh {
        mesh(along: layout.centerline(balanceAngle: balanceAngle), width: layout.width,
             height: layout.top - layout.bottom)
    }

    /// The ETA 6497's (`Calibre.eta6497.hairspring`).
    public static func mesh(balanceAngle: Double) -> Mesh {
        mesh(Calibre.eta6497.hairspring, balanceAngle: balanceAngle)
    }

    static func mesh(along centerline: [SIMD2<Double>], width: Double, height: Double) -> Mesh {
        let n = centerline.count
        // Each point's sideways direction (to the left of the way the strip runs), averaged
        // between the segments either side so the walls are shaded smoothly.
        let sideways = (0..<n).map { i -> SIMD2<Double> in
            let d = simd_normalize(centerline[min(i + 1, n - 1)] - centerline[max(i - 1, 0)])
            return SIMD2(-d.y, d.x)
        }
        let left = (0..<n).map { centerline[$0] + sideways[$0] * width / 2 }
        let right = (0..<n).map { centerline[$0] - sideways[$0] * width / 2 }
        let h = Float(height / 2)
        func p(_ q: SIMD2<Double>, _ z: Float) -> SIMD3<Float> { SIMD3(Float(q.x), Float(q.y), z) }

        var mesh = Mesh()
        // Top and bottom faces.
        for (z, normal) in [(h, SIMD3<Float>(0, 0, 1)), (-h, SIMD3<Float>(0, 0, -1))] {
            let r = right.map { mesh.addVertex(p($0, z), normal: normal) }
            let l = left.map { mesh.addVertex(p($0, z), normal: normal) }
            for i in 0..<(n - 1) {
                if z > 0 {
                    mesh.addTriangle(r[i], r[i + 1], l[i + 1])
                    mesh.addTriangle(r[i], l[i + 1], l[i])
                } else {
                    mesh.addTriangle(r[i], l[i + 1], r[i + 1])
                    mesh.addTriangle(r[i], l[i], l[i + 1])
                }
            }
        }
        // Walls round the strip's outline, counterclockwise (material on the left): out along
        // the right edge, across the far end, back along the left edge, across the near end.
        // Each edge a→b faces to its right.
        func wall(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ na: SIMD2<Double>, _ nb: SIMD2<Double>) {
            let normalA = SIMD3(Float(na.x), Float(na.y), 0), normalB = SIMD3(Float(nb.x), Float(nb.y), 0)
            let aBottom = mesh.addVertex(p(a, -h), normal: normalA)
            let bBottom = mesh.addVertex(p(b, -h), normal: normalB)
            let bTop = mesh.addVertex(p(b, h), normal: normalB)
            let aTop = mesh.addVertex(p(a, h), normal: normalA)
            mesh.addTriangle(aBottom, bBottom, bTop)
            mesh.addTriangle(aBottom, bTop, aTop)
        }
        for i in 0..<(n - 1) {
            wall(right[i], right[i + 1], -sideways[i], -sideways[i + 1])
            wall(left[i + 1], left[i], sideways[i + 1], sideways[i])
        }
        let forward = { (i: Int) -> SIMD2<Double> in SIMD2(sideways[i].y, -sideways[i].x) }
        wall(right[n - 1], left[n - 1], forward(n - 1), forward(n - 1))
        wall(left[0], right[0], -forward(0), -forward(0))
        return mesh
    }
}

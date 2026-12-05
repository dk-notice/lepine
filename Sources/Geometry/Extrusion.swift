import Foundation
import simd

/// Pushes a flat outline out into a solid slab, from z = -thickness/2 to +thickness/2: a top
/// and bottom face, and a side wall along every loop.
public enum Extrusion {
    /// Side-wall corners sharper than this get a crisp edge (each face keeps its own normal);
    /// gentler ones, like the many short segments of a circle or a tooth's rounded tip, are shaded
    /// smoothly.
    static let creaseAngle = 30.0 * Double.pi / 180

    public static func mesh(of outline: Outline, thickness: Double) -> Mesh {
        var mesh = Mesh()
        let halfThickness = Float(thickness / 2)
        let (points, triangles) = Triangulation.triangulate(outline)

        // Top and bottom: one vertex per outline point on each face, flat normals.
        let top = points.map { mesh.addVertex(SIMD3(Float($0.x), Float($0.y), halfThickness), normal: [0, 0, 1]) }
        let bottom = points.map { mesh.addVertex(SIMD3(Float($0.x), Float($0.y), -halfThickness), normal: [0, 0, -1]) }
        for t in triangles {
            mesh.addTriangle(top[t.x], top[t.y], top[t.z])
            mesh.addTriangle(bottom[t.x], bottom[t.z], bottom[t.y])
        }

        for loop in [outline.outer] + outline.holes {
            addSideWall(of: loop, halfThickness: halfThickness, to: &mesh)
        }
        return mesh
    }

    /// Material is on the left of every loop (`Outline`), so each edge's outward normal points to
    /// its right.
    private static func addSideWall(of loop: [SIMD2<Double>], halfThickness: Float, to mesh: inout Mesh) {
        let n = loop.count
        let edgeNormals = (0..<n).map { i -> SIMD2<Double> in
            let d = simd_normalize(loop[(i + 1) % n] - loop[i])
            return SIMD2(d.y, -d.x)
        }
        // The normal each edge uses at its start and its end: shared with the neighboring edge
        // where the corner is gentle, the edge's own where it is sharp.
        func cornerNormal(at i: Int, for edge: Int) -> SIMD2<Double> {
            let before = edgeNormals[(i + n - 1) % n], after = edgeNormals[i]
            let turn = acos(max(-1, min(1, simd_dot(before, after))))
            return turn < creaseAngle ? simd_normalize(before + after) : edgeNormals[edge]
        }
        for i in 0..<n {
            let j = (i + 1) % n
            let (a, b) = (loop[i], loop[j])
            let (na, nb) = (cornerNormal(at: i, for: i), cornerNormal(at: j, for: i))
            let normalA = SIMD3(Float(na.x), Float(na.y), 0), normalB = SIMD3(Float(nb.x), Float(nb.y), 0)
            let aBottom = mesh.addVertex(SIMD3(Float(a.x), Float(a.y), -halfThickness), normal: normalA)
            let bBottom = mesh.addVertex(SIMD3(Float(b.x), Float(b.y), -halfThickness), normal: normalB)
            let bTop = mesh.addVertex(SIMD3(Float(b.x), Float(b.y), halfThickness), normal: normalB)
            let aTop = mesh.addVertex(SIMD3(Float(a.x), Float(a.y), halfThickness), normal: normalA)
            mesh.addTriangle(aBottom, bBottom, bTop)
            mesh.addTriangle(aBottom, bTop, aTop)
        }
    }
}

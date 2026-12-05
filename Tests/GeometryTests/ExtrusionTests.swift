import Testing
@testable import Geometry

/// Simple shapes whose answers are known by hand, so a fault in triangulation or extrusion shows
/// up here before it hides inside a wheel's thousands of triangles.
@Suite struct ExtrusionTests {
    /// A 4 × 4 square with a 2 × 2 square hole off center: area 12.
    let squareWithHole = Outline(
        outer: [[0, 0], [4, 0], [4, 4], [0, 4]],
        holes: [[[1, 1], [1, 3], [3, 3], [3, 1]]])

    /// An L (non-convex, so some corners are not ears): area 3.
    let lShape = Outline(outer: [[0, 0], [2, 0], [2, 1], [1, 1], [1, 2], [0, 2]])

    @Test(arguments: [("square with hole", 12.0), ("L", 3.0)])
    func topFaceCoversTheOutline(name: String, area: Double) {
        let outline = name == "L" ? lShape : squareWithHole
        #expect(abs(outline.area - area) < 1e-12)
        let (points, triangles) = Triangulation.triangulate(outline)
        let covered = triangles.reduce(0.0) { sum, t in
            sum + Triangulation.cross(points[t.y] - points[t.x], points[t.z] - points[t.x]) / 2
        }
        #expect(abs(covered - area) < 1e-9)
        // Every triangle counterclockwise, none a sliver.
        for t in triangles {
            #expect(Triangulation.cross(points[t.y] - points[t.x], points[t.z] - points[t.x]) > 1e-9)
        }
    }

    @Test func slabIsClosedAndHoldsAreaTimesThickness() {
        let mesh = Extrusion.mesh(of: squareWithHole, thickness: 0.5)
        #expect(MeshChecks.edgeProblems(mesh).isEmpty)
        #expect(abs(MeshChecks.volume(mesh) - 12 * 0.5) < 1e-5)
    }
}

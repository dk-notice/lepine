import Foundation
import Movement
import Testing
@testable import Geometry

/// Turned parts (step 12-2): a jewel spun from its cross-section is one closed surface with
/// nothing inside it, so the ray-traced ruby has no false faces.
@Suite struct TurnedShapeTests {
    /// Every jewel's mesh is closed and faces outwards, holds its rings' volume, and its surface
    /// is only what shows: the walls, the top and bottom, and at each step the part of one ring's
    /// face the next doesn't cover. Stacked slabs would add the faces where two meet, inside.
    @Test func everyJewelIsOneClosedSurfaceWithNothingInside() throws {
        for part in Jewels.parts {
            let turning = try #require(part.turning, "\(part.name) is not turned")
            let mesh = FramePartShape.mesh(for: part)
            #expect(MeshChecks.edgeProblems(mesh).isEmpty, "\(part.name)")

            // The circle is drawn as a regular polygon of n sides; measure against that polygon.
            let n = Double(TurnedShape.segmentCount(radius: turning.rings.map(\.outer).max()!))
            let discArea = { (r: Double) in n / 2 * sin(2 * .pi / n) * r * r }
            let perimeter = { (r: Double) in n * 2 * r * sin(.pi / n) }
            let rings = turning.rings
            let volume = rings.reduce(0) { $0 + (discArea($1.outer) - discArea($1.inner)) * ($1.top - $1.bottom) }
            var surface = rings.reduce(0) { $0 + (perimeter($1.outer) + perimeter($1.inner)) * ($1.top - $1.bottom) }
            surface += discArea(rings.first!.outer) - discArea(rings.first!.inner)
            surface += discArea(rings.last!.outer) - discArea(rings.last!.inner)
            for (lower, upper) in zip(rings, rings.dropFirst()) {
                surface += abs(discArea(lower.outer) - discArea(upper.outer)) + abs(discArea(lower.inner) - discArea(upper.inner))
            }
            // Volume measured about the jewel's own axis: single-precision positions 10 mm out
            // lose too much in the divergence theorem's sum.
            var centered = mesh
            centered.positions = mesh.positions.map { $0 - SIMD3(Float(turning.axis.x), Float(turning.axis.y), 0) }
            let meshSurface = (0..<mesh.triangleCount).reduce(0.0) { $0 + Double(MeshChecks.triangleArea(mesh, $1)) }
            #expect(abs(MeshChecks.volume(centered) - volume) < 1e-4 * volume, "\(part.name): \(MeshChecks.volume(centered)) against \(volume)")
            #expect(abs(meshSurface - surface) < 1e-4 * surface, "\(part.name): \(meshSurface) against \(surface)")
        }
    }
}

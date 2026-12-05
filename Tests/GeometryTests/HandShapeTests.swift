import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

@Suite struct HandShapeTests {
    @Test(arguments: Hand.allCases)
    func meshIsClosedWithNoGaps(hand: Hand) {
        let problems = MeshChecks.edgeProblems(HandShape.mesh(for: hand.spec))
        #expect(problems.isEmpty, "\(problems.count) bad edges, e.g. \(problems.prefix(3))")
    }

    @Test(arguments: Hand.allCases)
    func meshHasNoBadValuesOrSlivers(hand: Hand) {
        let mesh = HandShape.mesh(for: hand.spec)
        #expect(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let slivers = (0..<mesh.triangleCount).filter { MeshChecks.triangleArea(mesh, $0) < 1e-9 }
        #expect(slivers.isEmpty, "\(slivers.count) zero-area triangles")
    }

    /// The faces point outwards, and the solid holds exactly the outline's area times thickness.
    @Test(arguments: Hand.allCases)
    func meshVolumeIsOutlineAreaTimesThickness(hand: Hand) {
        let spec = hand.spec
        let volume = MeshChecks.volume(HandShape.mesh(for: spec))
        let expected = HandShape.outline(for: spec).area * spec.thickness
        #expect(expected > 0)
        #expect(abs(volume - expected) / expected < 1e-4)
    }

    /// The tip is the point furthest out along +X, at the spec's length, on the axis; the outline
    /// is the same on both sides of the axis.
    @Test(arguments: Hand.allCases)
    func handPointsAlongXToItsLength(hand: Hand) {
        let outer = HandShape.outline(for: hand.spec).outer
        let tip = outer.max { $0.x < $1.x }!
        #expect(abs(tip.x - hand.spec.length) < 1e-9 && abs(tip.y) < 1e-9)
        for p in outer {
            let mirrored = outer.contains { simd_distance($0, SIMD2(p.x, -p.y)) < 1e-9 }
            #expect(mirrored, "\(p) has no mirror image")
        }
    }

    /// A Breguet hand's ring is open: the outline has a hole for it, plus the hub's hole if any.
    @Test(arguments: Hand.allCases)
    func ringAndHubHolesAreOpen(hand: Hand) {
        let spec = hand.spec
        let holes = HandShape.outline(for: spec).holes.count
        #expect(holes == (spec.ring == nil ? 0 : 1) + (spec.holeRadius > 0 ? 1 : 0))
    }
}

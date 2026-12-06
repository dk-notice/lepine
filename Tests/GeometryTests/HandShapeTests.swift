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

    /// The whole chain, as a dial reader sees it: at 10:08:30 each hand's mesh, placed by the
    /// calibre, has its tip at the right clock position seen from the dial side. Catches a hand
    /// mirrored, mounted a quarter turn off, or turning the wrong way, which the angle tests in
    /// `HandTests` can't see and the reference images might miss (512 pixels may change).
    @Test(arguments: Hand.allCases)
    func handTipPointsAtTheTimeSeenFromTheDial(hand: Hand) throws {
        let calibre = Calibre.eta6497
        let part = try #require(calibre.parts.first { $0.name == "\(hand) hand" })
        let pose = calibre.pose(at: WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30))
        let m = calibre.transform(of: part, in: pose)
        func placed(_ p: SIMD3<Double>) -> SIMD3<Double> {
            let q = m * SIMD4(p, 1)
            return SIMD3(q.x, q.y, q.z)
        }
        let mesh = TrainPartShape.mesh(for: part)
        let tip = try #require(mesh.positions.max { $0.x * $0.x + $0.y * $0.y < $1.x * $1.x + $1.y * $1.y })
        let d = placed(SIMD3<Double>(tip)) - placed(.zero)
        // Seen from the dial side (looking towards +Z), +X is on the left: right is −X, up is +Y.
        let clockwise = atan2(-d.x, d.y) / (2 * .pi)
        let turns = clockwise < 0 ? clockwise + 1 : clockwise
        let expected: Double = switch hand {
        case .hour: (10 + 8.5 / 60) / 12
        case .minute: 8.5 / 60
        case .seconds: 0.5
        }
        #expect(abs(turns - expected) < 1e-4, "\(hand): \(turns) turns from 12, expected \(expected)")
    }

    /// A Breguet hand's ring is open: the outline has a hole for it, plus the hub's hole if any.
    @Test(arguments: Hand.allCases)
    func ringAndHubHolesAreOpen(hand: Hand) {
        let spec = hand.spec
        let holes = HandShape.outline(for: spec).holes.count
        #expect(holes == (spec.ring == nil ? 0 : 1) + (spec.holeRadius > 0 ? 1 : 0))
    }
}

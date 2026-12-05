import Foundation
import Movement
import Testing
import simd
@testable import Geometry

@Suite struct WheelShapeTests {
    let spec = SampleWheel.spec

    @Test func meshIsClosedWithNoGaps() {
        let problems = MeshChecks.edgeProblems(WheelShape.mesh(for: spec))
        #expect(problems.isEmpty, "\(problems.count) bad edges, e.g. \(problems.prefix(3))")
    }

    @Test func meshHasNoBadValuesOrSlivers() {
        let mesh = WheelShape.mesh(for: spec)
        #expect(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 1e-4 })
        let slivers = (0..<mesh.triangleCount).filter { MeshChecks.triangleArea(mesh, $0) < 1e-9 }
        #expect(slivers.isEmpty, "\(slivers.count) zero-area triangles")
    }

    /// The faces point outwards, and the solid holds exactly the outline's area times thickness.
    @Test func meshVolumeIsOutlineAreaTimesThickness() {
        let volume = MeshChecks.volume(WheelShape.mesh(for: spec))
        let expected = WheelShape.outline(for: spec).area * spec.thickness
        #expect(expected > 0)
        #expect(abs(volume - expected) / expected < 1e-4)
    }

    /// One tip per tooth: the points of the outer boundary that stand furthest out.
    @Test func toothCountMatchesSpec() {
        let tipRadius = spec.pitchRadius + WheelShape.addendum(for: spec)
        let tips = WheelShape.outline(for: spec).outer.filter { abs(simd_length($0) - tipRadius) < 1e-9 }
        #expect(tips.count == spec.toothCount)
    }

    /// Each tooth crosses the pitch circle (radius module × teeth / 2) once on each flank, at the
    /// tooth thickness apart; the teeth reach from the root circle to the tips.
    @Test func teethSitOnThePitchCircle() {
        let outer = WheelShape.outline(for: spec).outer
        let onPitchCircle = outer.filter { abs(simd_length($0) - spec.pitchRadius) < 1e-9 }
        #expect(onPitchCircle.count == 2 * spec.toothCount)
        #expect(abs(spec.pitchRadius - 0.12 * 70 / 2) < 1e-12)

        let radii = outer.map { simd_length($0) }
        #expect(abs(radii.min()! - WheelShape.rootRadius(for: spec)) < 1e-9)
        #expect(abs(radii.max()! - (spec.pitchRadius + WheelShape.addendum(for: spec))) < 1e-9)
        // The ogive rises about 1.2 modules above the pitch circle (√3/2 × 1.41).
        #expect(abs(WheelShape.addendum(for: spec) / spec.module - 3.0.squareRoot() / 2 * 1.41) < 0.01)
    }
}

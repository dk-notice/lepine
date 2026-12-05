import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// Every wheel and pinion of the movement, so each tooth count, form and spoke layout is built
/// and checked.
private let trainGears: [WheelSpec] = Watch.parts.compactMap {
    if case .toothed(let spec) = $0.shape { spec } else { nil }
}

@Suite struct WheelShapeTests {
    @Test(arguments: trainGears)
    func meshIsClosedWithNoGaps(spec: WheelSpec) {
        let problems = MeshChecks.edgeProblems(WheelShape.mesh(for: spec))
        #expect(problems.isEmpty, "\(problems.count) bad edges, e.g. \(problems.prefix(3))")
    }

    @Test(arguments: trainGears)
    func meshHasNoBadValuesOrSlivers(spec: WheelSpec) {
        let mesh = WheelShape.mesh(for: spec)
        #expect(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(mesh.normals.allSatisfy { abs(simd_length($0) - 1) < 1e-4 })
        let slivers = (0..<mesh.triangleCount).filter { MeshChecks.triangleArea(mesh, $0) < 1e-9 }
        #expect(slivers.isEmpty, "\(slivers.count) zero-area triangles")
    }

    /// The faces point outwards, and the solid holds exactly the outline's area times thickness.
    @Test(arguments: trainGears)
    func meshVolumeIsOutlineAreaTimesThickness(spec: WheelSpec) {
        let volume = MeshChecks.volume(WheelShape.mesh(for: spec))
        let expected = WheelShape.outline(for: spec).area * spec.thickness
        #expect(expected > 0)
        #expect(abs(volume - expected) / expected < 1e-4)
    }

    /// One tip per tooth: the points of the outer boundary that stand furthest out.
    @Test(arguments: trainGears)
    func toothCountMatchesSpec(spec: WheelSpec) {
        let tipRadius = WheelShape.tipRadius(for: spec)
        let tips = WheelShape.outline(for: spec).outer.filter { abs(simd_length($0) - tipRadius) < 1e-9 }
        #expect(tips.count == spec.toothCount)
    }

    /// Each tooth crosses the pitch circle (radius module × teeth / 2) once on each flank. (Not
    /// the escape wheel's club teeth, which mesh with no gear.)
    @Test(arguments: trainGears.filter { if case .clubTooth = $0.form { false } else { true } })
    func teethSitOnThePitchCircle(spec: WheelSpec) {
        let outer = WheelShape.outline(for: spec).outer
        let onPitchCircle = outer.filter { abs(simd_length($0) - spec.pitchRadius) < 1e-9 }
        #expect(onPitchCircle.count == 2 * spec.toothCount)
    }

    /// The outer boundary reaches from the root circle to the tips and no further.
    @Test(arguments: trainGears)
    func teethReachFromRootToTip(spec: WheelSpec) {
        let radii = WheelShape.outline(for: spec).outer.map { simd_length($0) }
        #expect(abs(radii.min()! - WheelShape.rootRadius(for: spec)) < 1e-9)
        #expect(abs(radii.max()! - WheelShape.tipRadius(for: spec)) < 1e-9)
    }

    /// A wheel's ogive rises about 1.2 modules above the pitch circle (√3/2 × 1.41); a pinion's
    /// rounded leaf about half its thickness (1.05 / 2), a little less on a small pinion, whose
    /// pitch circle curves away under the leaf.
    @Test func tipsRiseTheirFormsHeight() {
        let wheel = GoingTrain.centerWheel, pinion = GoingTrain.thirdPinion
        #expect(abs(WheelShape.addendum(for: wheel) / wheel.module - 3.0.squareRoot() / 2 * 1.41) < 0.01)
        #expect(abs(WheelShape.addendum(for: pinion) / pinion.module - 1.05 / 2) < 0.05)
    }

    /// A spec with no spokes and no hole is one solid piece: its area is just the toothed disc's.
    @Test func pinionIsSolid() {
        let outline = WheelShape.outline(for: GoingTrain.thirdPinion)
        #expect(outline.holes.isEmpty)
        let r = WheelShape.rootRadius(for: GoingTrain.thirdPinion)
        #expect(outline.area > .pi * r * r)
    }
}

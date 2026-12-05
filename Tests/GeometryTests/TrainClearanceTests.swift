import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The going train's parts placed as they are drawn: meshing teeth interlock without passing
/// through each other, and no part touches a part of another arbor it doesn't mesh with.
@Suite struct TrainClearanceTests {
    /// A gear's outer boundary in a form that answers "how far out does it reach at this angle"
    /// quickly: the boundary is star-shaped round its axis (every ray from the axis crosses it
    /// once), so each angle has one radius.
    struct Profile {
        let angles: [Double]   // increasing, -π..<π
        let radii: [Double]

        init(_ spec: WheelSpec) {
            let points = WheelShape.outline(for: spec).outer
                .map { (atan2($0.y, $0.x), simd_length($0)) }
                .sorted { $0.0 < $1.0 }
            angles = points.map(\.0)
            radii = points.map(\.1)
        }

        /// The boundary's radius at `angle`, between the two outline points either side of it.
        func radius(at angle: Double) -> Double {
            var i = angles.firstIndex { $0 > angle } ?? angles.count
            let after = i % angles.count
            i = (i - 1 + angles.count) % angles.count
            var a0 = angles[i], a1 = angles[after]
            if a1 <= a0 { a1 += 2 * .pi }
            var a = angle
            if a < a0 { a += 2 * .pi }
            let t = a1 > a0 ? (a - a0) / (a1 - a0) : 0
            // Along the straight edge between the two points, not along a circle.
            let p0 = radii[i] * SIMD2(cos(a0), sin(a0)), p1 = radii[after] * SIMD2(cos(a1), sin(a1))
            let d = SIMD2(cos(a), sin(a))
            let edge = p1 - p0
            let denominator = d.x * edge.y - d.y * edge.x
            if abs(denominator) < 1e-15 { return radii[i] + t * (radii[after] - radii[i]) }
            let s = (p0.x * edge.y - p0.y * edge.x) / denominator
            return s
        }
    }

    /// How deep the gear `b` (outline points, already placed) reaches into gear `a`, in mm.
    /// Zero or negative when it doesn't.
    private func penetration(of b: [SIMD2<Double>], into a: Profile, at center: SIMD2<Double>,
                             angle: Double) -> Double {
        var deepest = -Double.infinity
        let reach = a.radii.max()!
        for p in b {
            let d = p - center
            let rho = simd_length(d)
            if rho > reach { continue }
            let local = atan2(d.y, d.x) - angle
            let wrapped = local - 2 * .pi * (local / (2 * .pi)).rounded()
            deepest = max(deepest, a.radius(at: wrapped) - rho)
        }
        return deepest
    }

    private func placed(_ spec: WheelSpec, on arbor: Arbor, beats: Double) -> [SIMD2<Double>] {
        let angle = GoingTrain.angle(of: arbor, beats: beats)
        let axis = GoingTrain.axis(of: arbor)
        return WheelShape.outline(for: spec).outer.map {
            axis + SIMD2($0.x * cos(angle) - $0.y * sin(angle), $0.x * sin(angle) + $0.y * cos(angle))
        }
    }

    /// Across one driver tooth's worth of turning, sampled finely (including the fractions of a
    /// beat the train passes through), neither gear's teeth enter the other's outline.
    @Test(arguments: GoingTrain.meshings.indices)
    func meshingTeethDontOverlap(index: Int) {
        let m = GoingTrain.meshings[index]
        let driver = Profile(m.driverGear), driven = Profile(m.drivenGear)
        let beatsPerTooth = Double(GoingTrain.beatsPerTurn(of: m.driver)) / Double(m.driverGear.toothCount)
        var worst = -Double.infinity
        for k in 0..<60 {
            let beats = 1_000 + beatsPerTooth * Double(k) / 60
            let a = placed(m.driverGear, on: m.driver, beats: beats)
            let b = placed(m.drivenGear, on: m.driven, beats: beats)
            worst = max(worst,
                        penetration(of: b, into: driver, at: GoingTrain.axis(of: m.driver),
                                    angle: GoingTrain.angle(of: m.driver, beats: beats)),
                        penetration(of: a, into: driven, at: GoingTrain.axis(of: m.driven),
                                    angle: GoingTrain.angle(of: m.driven, beats: beats)))
        }
        // A thousandth of a millimeter: the outlines are polygons, not true curves.
        #expect(worst < 0.001, "\(m.driver)–\(m.driven): teeth overlap by \(worst) mm")
    }

    /// The teeth are in mesh at all: as a driver tooth points at the driven axis, its tip reaches
    /// past the driven gear's tips into the gap.
    @Test(arguments: GoingTrain.meshings.indices)
    func meshingTeethEngage(index: Int) {
        let m = GoingTrain.meshings[index]
        let d = GoingTrain.axis(of: m.driven) - GoingTrain.axis(of: m.driver)
        let reach = WheelShape.tipRadius(for: m.driverGear) + WheelShape.tipRadius(for: m.drivenGear)
        #expect(reach > simd_length(d) + 0.5 * m.driverGear.module)
    }

    /// Parts on different arbors whose heights overlap stay apart by their outer radii, unless
    /// they are the two gears of a mesh.
    @Test func unmeshedPartsDontTouch() {
        let parts = GoingTrain.parts
        func meshes(_ a: TrainPart, _ b: TrainPart) -> Bool {
            GoingTrain.meshings.contains { m in
                [(m.driver, m.driverGear), (m.driven, m.drivenGear)].allSatisfy { arbor, gear in
                    (a.arbor == arbor && a.shape == .toothed(gear)) || (b.arbor == arbor && b.shape == .toothed(gear))
                }
            }
        }
        for (i, a) in parts.enumerated() {
            for b in parts[(i + 1)...] where a.arbor != b.arbor {
                guard a.bottom < b.top && b.bottom < a.top, !meshes(a, b) else { continue }
                let apart = simd_length(GoingTrain.axis(of: a.arbor) - GoingTrain.axis(of: b.arbor))
                let reach = TrainPartShape.outerRadius(of: a) + TrainPartShape.outerRadius(of: b)
                #expect(apart - reach > 0.02, "\(a.name) and \(b.name): \(apart - reach) mm clearance")
            }
        }
    }
}

import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The movement's parts placed as they are drawn: meshing teeth interlock without passing through
/// each other, and no part touches a part of another arbor it doesn't mesh with. (The pallet fork
/// against the escape wheel: `EscapementClearanceTests`; against the balance:
/// `BalanceClearanceTests`.)
@Suite struct TrainClearanceTests {
    /// A gear's outer boundary in a form that answers "how far out does it reach at this angle":
    /// the boundary is star-shaped round its axis (every ray from the axis crosses it once), so
    /// each angle has one radius. The points are kept in outline order, with angles unwrapped
    /// into one increasing run, so the two ends of a radial flank (same angle, different radii)
    /// stay in the order the outline walks them.
    struct Profile {
        let points: [SIMD2<Double>]
        let angles: [Double]   // unwrapped, increasing (flat along radial flanks)
        let reach: Double

        init(_ spec: WheelSpec) {
            points = WheelShape.outline(for: spec).outer
            var unwrapped: [Double] = []
            for p in points {
                var a = atan2(p.y, p.x)
                if let last = unwrapped.last {
                    while a < last - .pi { a += 2 * .pi }
                }
                unwrapped.append(a)
            }
            angles = unwrapped
            reach = points.map { simd_length($0) }.max()!
        }

        /// The boundary's radius at `angle`: where the ray at that angle crosses the outline edge
        /// whose angles span it.
        func radius(at angle: Double) -> Double {
            let start = angles[0]
            var a = angle
            while a < start { a += 2 * .pi }
            while a >= start + 2 * .pi { a -= 2 * .pi }
            for i in points.indices {
                let j = (i + 1) % points.count
                let a0 = angles[i], a1 = j == 0 ? start + 2 * .pi : angles[j]
                guard a0 <= a, a < a1, a1 - a0 > 1e-12 else { continue }
                let p0 = points[i], edge = points[j] - p0
                let d = SIMD2(cos(a), sin(a))
                return (p0.x * edge.y - p0.y * edge.x) / (d.x * edge.y - d.y * edge.x)
            }
            preconditionFailure("angle \(angle) not covered by the outline")
        }
    }

    /// How deep the gear `b` (outline points, already placed) reaches into gear `a`, in mm.
    /// Zero or negative when it doesn't.
    private func penetration(of b: [SIMD2<Double>], into a: Profile, at center: SIMD2<Double>,
                             angle: Double) -> Double {
        var deepest = -Double.infinity
        let reach = a.reach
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
    @Test(arguments: Watch.meshings.indices)
    func meshingTeethDontOverlap(index: Int) {
        let m = Watch.meshings[index]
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
    @Test(arguments: Watch.meshings.indices)
    func meshingTeethEngage(index: Int) {
        let m = Watch.meshings[index]
        let d = GoingTrain.axis(of: m.driven) - GoingTrain.axis(of: m.driver)
        let reach = WheelShape.tipRadius(for: m.driverGear) + WheelShape.tipRadius(for: m.drivenGear)
        #expect(reach > simd_length(d) + 0.5 * m.driverGear.module)
    }

    /// Parts on different arbors whose heights overlap stay apart by their outer radii, unless
    /// they are the two gears of a mesh, or the pallet fork and the escape arbor or the balance,
    /// whose parts reach round each other (`EscapementClearanceTests` and `BalanceClearanceTests`
    /// check them by their true outlines). Parts on one axis
    /// (the hour wheel round the cannon pinion) must instead fit one inside the other's hole.
    @Test func unmeshedPartsDontTouch() {
        let parts = Watch.parts
        func meshes(_ a: TrainPart, _ b: TrainPart) -> Bool {
            Watch.meshings.contains { m in
                [(m.driver, m.driverGear), (m.driven, m.drivenGear)].allSatisfy { arbor, gear in
                    (a.arbor == arbor && a.shape == .toothed(gear)) || (b.arbor == arbor && b.shape == .toothed(gear))
                }
            }
        }
        for (i, a) in parts.enumerated() {
            for b in parts[(i + 1)...] where a.arbor != b.arbor {
                guard a.bottom < b.top && b.bottom < a.top, !meshes(a, b) else { continue }
                if [[.palletFork, .escape], [.palletFork, .balance]].contains(Set([a.arbor, b.arbor])) { continue }
                let apart = simd_length(Watch.axis(of: a.arbor) - Watch.axis(of: b.arbor))
                let clearance = apart < 1e-9
                    ? max(holeRadius(of: a) - TrainPartShape.outerRadius(of: b),
                          holeRadius(of: b) - TrainPartShape.outerRadius(of: a))
                    : apart - TrainPartShape.outerRadius(of: a) - TrainPartShape.outerRadius(of: b)
                #expect(clearance > 0.02, "\(a.name) and \(b.name): \(clearance) mm clearance")
            }
        }
    }

    /// The radius of the hole through a part's middle; 0 if it is solid there.
    private func holeRadius(of part: TrainPart) -> Double {
        switch part.shape {
        case .toothed(let spec): spec.arborHoleDiameter / 2
        case .round(_, let holeRadius): holeRadius
        case .hand(let spec): spec.holeRadius
        case .outline: 0
        }
    }
}

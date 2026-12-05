import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The pallet fork and the escape wheel as they are drawn, by their true outlines: through both
/// swings of the fork, no stone cuts into a tooth, and at rest the locking stone holds a tooth.
@Suite struct EscapementClearanceTests {
    /// The parts of the fork and of the escape arbor.
    private let forkParts = Watch.parts.filter { $0.arbor == .palletFork }
    private let escapeParts = Watch.parts.filter { $0.arbor == .escape }

    private func placed(_ part: TrainPart, at time: WatchTime) -> [SIMD2<Double>] {
        FlatOutlines.placed(part, in: Watch.pose(at: time))
    }

    private func distance(_ p: SIMD2<Double>, toBoundaryOf shape: [SIMD2<Double>]) -> Double {
        FlatOutlines.distance(p, toBoundaryOf: shape)
    }

    /// Moments through the lifts of two beats, one each way (10:08:30 + 1/6 s and + 2/6 s),
    /// 300 each, and the rest between them.
    private var moments: [WatchTime] {
        let lift = Escapement.liftDuration
        var seconds: [Double] = [36_510.1, 36_510.25]
        for k in [1.0, 2.0] {
            let end: Double = 36_510 + k / 6
            for i in 0...300 { seconds.append(end - lift * (1 - Double(i) / 300)) }
        }
        return seconds.map { WatchTime(secondsSinceMidnight: $0) }
    }

    /// No part of the fork cuts into a part of the escape arbor at the same height by a
    /// thousandth of a millimeter or more, at any of the moments.
    @Test func forkNeverCutsIntoTheEscapeWheel() {
        let worst = FlatOutlines.worstOverlap(between: .palletFork, and: .escape, at: moments)
        #expect(worst.depth < 0.001, "\(worst.what): \(worst.depth) mm")
    }

    /// At rest the locking stone holds a tooth: it reaches more than 0.05 mm inside the teeth's
    /// tips and touches a tooth (within 0.001 mm); the other stone stands clear.
    @Test func lockingStoneHoldsATooth() {
        let wheel = escapeParts.first { $0.name == "escape wheel" }!
        let tip = WheelShape.tipRadius(for: GoingTrain.escapeWheel)
        let axis = Watch.axis(of: .escape)
        for (time, locking) in [(36_510.1, "exit stone"), (36_510.25, "entry stone")] {
            let t = WatchTime(secondsSinceMidnight: time)
            let teeth = placed(wheel, at: t)
            for stone in forkParts where stone.metal == .ruby {
                let corners = placed(stone, at: t)
                let gap = min(corners.map { distance($0, toBoundaryOf: teeth) }.min()!,
                              teeth.map { distance($0, toBoundaryOf: corners) }.min()!)
                if stone.name == locking {
                    let reach = corners.map { simd_distance($0, axis) }.min()!
                    #expect(tip - reach > 0.05, "\(stone.name) at \(time): only \(tip - reach) mm deep")
                    #expect(gap < 0.001, "\(stone.name) at \(time): \(gap) mm from the tooth")
                } else {
                    #expect(gap > 0.005, "\(stone.name) at \(time): touching")
                }
            }
        }
    }

    /// The fork's pieces are closed solids with their faces outwards (outlines counterclockwise).
    @Test func forkPartsAreClosedSolids() {
        for part in forkParts {
            let mesh = TrainPartShape.mesh(for: part)
            #expect(MeshChecks.edgeProblems(mesh).isEmpty, "\(part.name)")
            #expect(MeshChecks.volume(mesh) > 0, "\(part.name)")
        }
    }
}

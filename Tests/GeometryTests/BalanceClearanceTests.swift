import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The balance against the pallet fork as they are drawn, by their true outlines, through a whole
/// swing there and back: the impulse pin passes through the notch and out past the horns, and
/// the guard pin passes the safety roller through its crescent.
@Suite struct BalanceClearanceTests {
    /// One period of the balance (a third of a second) from 10:08:30: every 0.1 ms through the
    /// two lifts, every 0.5 ms the rest of the way.
    private var moments: [WatchTime] {
        let start = 36_510.0, lift = Escapement.liftDuration
        var seconds = stride(from: start, to: start + 1.0 / 3, by: 0.0005).map { $0 }
        for k in [1.0, 2.0] {
            let end = start + k / 6
            seconds += stride(from: end - lift, through: end, by: 0.000_1).map { $0 }
        }
        return seconds.map { WatchTime(secondsSinceMidnight: $0) }
    }

    /// No part of the balance cuts into a part of the fork at the same height by a thousandth of
    /// a millimeter or more, at any of the moments: the impulse pin clears the horns (shaped to
    /// its path) and the notch's walls, and the guard pin clears the safety roller.
    @Test func balanceNeverCutsIntoTheFork() {
        let worst = FlatOutlines.worstOverlap(between: .balance, and: .palletFork, at: moments)
        #expect(worst.depth < 0.001, "\(worst.what): \(worst.depth) mm")
    }

    /// Nothing on another arbor at the hairspring's heights reaches within 0.02 mm of the circle
    /// the spring fills (its outer arc's radius plus half the strip). The spring isn't a
    /// `TrainPart`, so `TrainClearanceTests` doesn't see it.
    @Test func nothingReachesIntoTheHairspring() {
        let reach = Hairspring.centerline(balanceAngle: 0).map { simd_length($0) }.max()! + Hairspring.width / 2
        for part in Watch.parts where part.arbor != .balance && part.bottom < Hairspring.top && Hairspring.bottom < part.top {
            let apart = simd_distance(Watch.axis(of: part.arbor), Balance.axis)
            let clearance = apart - TrainPartShape.outerRadius(of: part) - reach
            #expect(clearance > 0.02, "\(part.name): \(clearance) mm")
        }
    }

    /// Between beats the guard pin stands close to the safety roller's edge (within 0.2 mm), so
    /// a knock that moved the fork off its banking would be stopped by the roller.
    @Test func guardPinStandsCloseToTheSafetyRollerAtEachBanking() {
        let roller = Watch.parts.first { $0.name == "safety roller" }!
        let guardPin = Watch.parts.first { $0.name == "guard pin" }!
        for seconds in [36_510.1, 36_510.25] {
            let pose = Watch.pose(at: WatchTime(secondsSinceMidnight: seconds))
            let r = FlatOutlines.placed(roller, in: pose), g = FlatOutlines.placed(guardPin, in: pose)
            let gap = g.map { FlatOutlines.distance($0, toBoundaryOf: r) }.min()!
            #expect(gap > 0.03 && gap < 0.2, "at \(seconds): \(gap) mm")
        }
    }

    /// The balance's pieces and the hairspring at every swing it is drawn at are closed solids,
    /// faces outwards.
    @Test func balanceAndHairspringAreClosedSolids() {
        for part in Watch.parts where part.arbor == .balance {
            let mesh = TrainPartShape.mesh(for: part)
            #expect(MeshChecks.edgeProblems(mesh).isEmpty, "\(part.name)")
            #expect(MeshChecks.volume(mesh) > 0, "\(part.name)")
        }
        for angle in [Hairspring.shapeAngles.first!, 0, Hairspring.shapeAngles.last!] {
            let mesh = HairspringShape.mesh(balanceAngle: angle)
            #expect(MeshChecks.edgeProblems(mesh).isEmpty, "hairspring at \(angle)")
            // The strip's cross-section times its length, within a few percent.
            let line = Hairspring.centerline(balanceAngle: angle)
            let length = zip(line, line.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
            let expected = length * Hairspring.width * (Hairspring.top - Hairspring.bottom)
            #expect(abs(MeshChecks.volume(mesh) / expected - 1) < 0.02, "hairspring at \(angle)")
        }
    }
}

import Foundation
import simd
import Testing
@testable import Movement

/// A calibre puts its parts where the flat "arbor axis + angle" placement did, and its tree of
/// frames carries a child frame with its parent, turned or tilted.
@Suite struct CalibreTests {
    private let calibre = Calibre.eta6497
    private let times = [0, 36_510, 36_510.163, 13_267.497, 86_399.995].map { WatchTime(secondsSinceMidnight: $0) }

    private func close(_ a: SIMD3<Double>, _ b: SIMD3<Double>, within tolerance: Double = 1e-12) -> Bool {
        simd_length(a - b) < tolerance
    }

    private func point(_ m: simd_double4x4, _ p: SIMD3<Double>) -> SIMD3<Double> {
        let q = m * SIMD4(p, 1)
        return SIMD3(q.x, q.y, q.z)
    }

    /// Every part of the 6497 sits on its arbor's axis at its mid-height, turned by its arbor's
    /// angle plus its mounting angle: the placement the app used before the tree.
    @Test func partsSitWhereTheirArborsPutThem() {
        for time in times {
            let pose = calibre.pose(at: time)
            for part in calibre.parts {
                let m = calibre.transform(of: part, in: pose)
                let axis = calibre.axis(of: part.arbor)
                let center = SIMD3(axis.x, axis.y, (part.bottom + part.top) / 2)
                let angle = pose.angle(of: part.arbor) + part.mountingAngle
                #expect(close(point(m, .zero), center), "\(part.name)")
                #expect(close(point(m, [1, 0, 0]), center + [cos(angle), sin(angle), 0]), "\(part.name)")
                #expect(close(point(m, [0, 0, 1]), center + [0, 0, 1]), "\(part.name)")
            }
        }
    }

    /// The calibre's pose is the escapement's and the gear train's, arbor by arbor.
    @Test func poseFollowsTheTrainAndTheEscapement() {
        for time in times {
            let pose = calibre.pose(at: time)
            let beats = calibre.escapement.trainBeats(at: time)
            #expect(pose.trainBeats == beats)
            for arbor in calibre.train.arbors {
                #expect(pose.angle(of: arbor) == calibre.train.angle(of: arbor, beats: beats))
            }
            #expect(pose.angle(of: .palletFork) == calibre.escapement.forkAngle(at: time))
            #expect(pose.angle(of: .balance) == Balance.restAngle + calibre.escapement.balanceAngle(at: time))
        }
    }

    /// Every arbor of the calibre has a frame and is geared, rocks or swings; every frame but
    /// the root has a parent listed before it (the calibre checks this as it is built).
    @Test func everyArborHasAFrame() {
        #expect(calibre.placements.first?.parent == nil)
        for arbor in calibre.arbors {
            #expect(calibre.placement(of: arbor).turning == .with(arbor))
        }
        #expect(Set(calibre.train.arbors + [.palletFork, .balance]) == Set(calibre.arbors))
    }

    /// The balance placed in the center arbor's frame, as a tourbillon's cage would carry it
    /// (the center arbor, on the plate's origin, standing in for a cage): the balance's parts go
    /// round with the center arbor's angle, and still turn with the balance inside it.
    @Test func childFrameIsCarriedRoundByItsParent() {
        let placements = calibre.placements.map { p -> Placement in
            var moved = p
            if p.turning == .with(.balance) || p.name == calibre.hairspringFrame {
                moved.parent = calibre.placement(of: .center).name
            }
            return moved
        }
        let caged = Calibre(
            name: "test cage", arbors: calibre.arbors, train: calibre.train, escapement: calibre.escapement,
            hairspring: calibre.hairspring, parts: calibre.parts, frameParts: [], placements: placements,
            hairspringFrame: calibre.hairspringFrame, dialFrame: calibre.dialFrame, dialAngle: 0,
            subdialCenter: calibre.subdialCenter)
        let rim = calibre.parts.first { $0.name == "balance rim" }!
        for time in times {
            let pose = caged.pose(at: time)
            let cageAngle = pose.angle(of: .center), balance = pose.angle(of: .balance)
            let m = caged.transform(of: rim, in: pose)
            let c = cos(cageAngle), s = sin(cageAngle)
            let axis = Balance.axis
            let center = SIMD3(axis.x * c - axis.y * s, axis.x * s + axis.y * c, (rim.bottom + rim.top) / 2)
            #expect(close(point(m, .zero), center))
            let along = cageAngle + balance
            #expect(close(point(m, [1, 0, 0]), center + [cos(along), sin(along), 0]))
        }
    }

    /// A tilted frame turns about its own Z axis, wherever that points: tilted a quarter turn
    /// about X, its Z axis lies along the parent's −Y, and turning it a quarter turn takes its X
    /// axis to the parent's +Z.
    @Test func tiltedFrameTurnsAboutItsOwnAxis() {
        let tilted = Placement("tilted", in: "main plate", at: [1, 2, 3],
                               orientation: simd_quatd(angle: .pi / 2, axis: [1, 0, 0]))
        let m = tilted.transform(turnedBy: .pi / 2, offset: [0, 0, 0.5])
        #expect(close(point(m, .zero), [1, 1.5, 3]))
        #expect(close(point(m, [1, 0, 0]), [1, 1.5, 4]))
        #expect(close(point(m, [0, 0, 1]), [1, 0.5, 3]))
    }
}

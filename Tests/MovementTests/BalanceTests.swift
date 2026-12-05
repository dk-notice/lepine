import Foundation
import Testing
import simd
@testable import Movement

/// The balance drives the pallet fork through its impulse pin, and its hairspring breathes.
@Suite struct BalanceTests {
    private let degree = Double.pi / 180

    /// The pin carries the fork exactly from one banking to the other: the entry banking at −22°
    /// and the exit banking at +22° (within a thousandth of a degree), so the fork doesn't jump
    /// where the lift starts or ends.
    @Test func impulsePinCarriesTheForkFromBankingToBanking() {
        let entry = Balance.forkAngle(drivenAt: -22 * degree), exit = Balance.forkAngle(drivenAt: 22 * degree)
        #expect(abs(entry - PalletFork.entryLockedAngle) < 0.001 * degree, "\((entry - PalletFork.entryLockedAngle) / degree)°")
        #expect(abs(exit - PalletFork.exitLockedAngle) < 0.001 * degree, "\((exit - PalletFork.exitLockedAngle) / degree)°")
    }

    /// Throughout each lift (sampled every 0.1 ms over two beats, one each way) the impulse pin's
    /// center lies on the notch's center line and its body between the notch's bottom (3.667 mm
    /// from the pallet arbor) and the horns' tips (4.389 mm).
    @Test func impulsePinSitsInTheNotchDuringTheLift() {
        var samples = 0
        for k in [1.0, 2.0] {
            let end = 36_510 + k / 6
            for t in stride(from: end - Escapement.liftDuration, through: end, by: 0.000_1) {
                let pose = Watch.pose(at: WatchTime(secondsSinceMidnight: t))
                let pin = Balance.impulsePin(at: pose.balanceAngle) - PalletFork.pivot
                let along = SIMD2(cos(pose.forkAngle), sin(pose.forkAngle))
                let x = simd_dot(pin, along), y = simd_dot(pin, SIMD2(-along.y, along.x))
                #expect(abs(y) < 1e-9, "at \(t): \(y) mm off the center line")
                #expect(x - 0.155 > 3.667 && x + 0.155 < 4.389, "at \(t): \(x) mm out")
                samples += 1
            }
        }
        #expect(samples > 150)
    }

    /// The hairspring's inner end turns with the balance and its outer end stays at the stud,
    /// at every swing it is drawn at.
    @Test func hairspringIsHeldAtTheColletAndTheStud() {
        let rest = Hairspring.centerline(balanceAngle: 0)
        for angle in Hairspring.shapeAngles {
            let line = Hairspring.centerline(balanceAngle: angle)
            let inner = atan2(line[0].y, line[0].x) - atan2(rest[0].y, rest[0].x)
            #expect(abs(remainder(inner - angle, 2 * .pi)) < 1e-9)
            #expect(abs(simd_length(line[0]) - simd_length(rest[0])) < 1e-9)
            #expect(simd_distance(line.last!, rest.last!) < 1e-9)
        }
    }

    /// The coils breathe: wound tightest at one end of the swing and most open at the other, the
    /// spacing changing by more than 10%, and never closer than 0.15 mm (three strip widths).
    @Test func hairspringCoilsBreatheWithoutTouching() {
        func spacing(at angle: Double) -> (min: Double, max: Double) {
            // Along the ray at 0°, the radii where the spiral crosses it: consecutive coils.
            let line = Hairspring.centerline(balanceAngle: angle)
            var radii: [Double] = []
            for (a, b) in zip(line, line.dropFirst()) where a.y < 0 && b.y >= 0 && a.x > 0 {
                radii.append(a.x + (b.x - a.x) * (-a.y) / (b.y - a.y))
            }
            let gaps = zip(radii, radii.dropFirst()).map { $1 - $0 }
            return (gaps.min()!, gaps.max()!)
        }
        let wound = spacing(at: -Escapement.balanceAmplitude), open = spacing(at: Escapement.balanceAmplitude)
        #expect(open.min / wound.max > 1.1, "wound \(wound), open \(open)")
        #expect(wound.min - Hairspring.width > 0.15, "wound \(wound)")
    }

    /// Each frame shows the shape made for the nearest balance angle, and the shapes cover the
    /// whole swing.
    @Test func nearestHairspringShapeIsChosen() {
        #expect(Hairspring.shapeIndex(for: 0) == 30)
        #expect(Hairspring.shapeIndex(for: -Escapement.balanceAmplitude) == 0)
        #expect(Hairspring.shapeIndex(for: Escapement.balanceAmplitude) == 60)
        let step = Hairspring.shapeAngles[1] - Hairspring.shapeAngles[0]
        for angle in stride(from: -Escapement.balanceAmplitude, through: Escapement.balanceAmplitude, by: 0.01) {
            #expect(abs(Hairspring.shapeAngles[Hairspring.shapeIndex(for: angle)] - angle) <= step / 2 + 1e-12)
        }
    }
}

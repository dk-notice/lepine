import Foundation
import Testing
@testable import Movement

/// The escapement's timing: the balance's swing, the train locked except while the balance
/// crosses the lift angle, the fork flicking between its bankings, and each beat ending exactly
/// half an escape-wheel tooth on.
@Suite struct EscapementTests {
    private func time(_ seconds: Double) -> WatchTime {
        WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + seconds)
    }

    private let degree = Double.pi / 180

    /// Three swings there and back a second: six passes through center, at 280° either side.
    @Test func balancePassesCenterSixTimesASecond() {
        var crossings = 0, widest = 0.0
        var previous = Escapement.balanceAngle(at: time(30))
        for i in 1...10_000 {
            let angle = Escapement.balanceAngle(at: time(30 + Double(i) / 10_000))
            if (angle > 0) != (previous > 0) { crossings += 1 }
            widest = max(widest, abs(angle))
            previous = angle
        }
        #expect(crossings == 6)
        #expect(abs(widest - 280 * degree) < 0.01 * degree)
    }

    /// Outside ±22° (half the 44° lift angle) the train stands at a whole beat and the fork rests
    /// on a banking; inside it, both move. Sampled every 0.1 ms across one second.
    @Test func trainMovesOnlyWhileTheBalanceIsWithinTheLift() {
        var movedInside = 0
        for i in 0..<10_000 {
            let t = time(30 + Double(i) / 10_000)
            let beats = Escapement.trainBeats(at: t)
            let fork = Escapement.forkAngle(at: t)
            let atBanking = fork == PalletFork.exitLockedAngle || fork == PalletFork.entryLockedAngle
            if abs(Escapement.balanceAngle(at: t)) > 22 * degree + 1e-9 {
                #expect(beats == beats.rounded() && atBanking, "moved at \(t.secondsSinceMidnight)")
            } else if beats != beats.rounded() && !atBanking {
                movedInside += 1
            }
        }
        // About 8.3 ms a beat, 6 beats: some 480 of the samples.
        #expect(movedInside > 400)
    }

    /// Each beat's motion ends on the beat: exactly a whole number of beats at each sixth of a
    /// second, so the seconds hand points exactly at each second; and it runs without a jump
    /// from rest into the lift and from the lift back to rest.
    @Test func eachBeatEndsExactlyHalfAToothOn() {
        let lift = Escapement.liftDuration
        for k in 0..<12 {
            let end = 36_510 * 6 + Double(k)      // 10:08:30 and the next 11 beats
            let t = end / 6
            #expect(Escapement.trainBeats(at: WatchTime(secondsSinceMidnight: t)) == end)
            // A thousandth of a degree of the escape wheel is 1/12,000 of a beat.
            let justBefore = Escapement.trainBeats(at: WatchTime(secondsSinceMidnight: t - 1e-7))
            let justAfterStart = Escapement.trainBeats(at: WatchTime(secondsSinceMidnight: t - lift + 1e-7))
            #expect(abs(justBefore - end) < 1.0 / 12_000, "beat \(k): \(justBefore)")
            #expect(abs(justAfterStart - (end - 1)) < 1.0 / 12_000, "beat \(k): \(justAfterStart)")
        }
    }

    /// With the fork against a banking, the escape wheel at rest is in contact with a locking
    /// face: it can't turn on (it is locked), yet stands less than a thousandth of a degree from
    /// the stone. Both bankings, both directions of the fork's swing.
    @Test func wheelRestsOnALockingFaceAtEachBanking() {
        for beat in [0.0, 1.0, 2.0, 3.0] {
            let resting = Escapement.wheelAdvance(fromBeat: beat, forkAngle: Escapement.banking(after: beat))
            let arriving = Escapement.wheelAdvance(fromBeat: beat, forkAngle: Escapement.banking(after: beat + 1))
            #expect(abs(resting) < 0.001 * degree, "after beat \(beat): \(resting / degree)°")
            #expect(abs(arriving - Escapement.halfTooth) < 0.001 * degree, "beat \(beat + 1): \(arriving / degree)°")
        }
    }

    /// The fork rests on the exit banking after even beats and the entry banking after odd ones,
    /// and crosses between them during the lift: with the balance at center it is near halfway
    /// (within 0.2°: it points at the impulse pin, and the bankings lie to one side of the line
    /// of centers).
    @Test func forkFlicksBetweenItsBankings() {
        #expect(Escapement.forkAngle(at: time(30.05)) == PalletFork.exitLockedAngle)
        #expect(Escapement.forkAngle(at: time(30.2)) == PalletFork.entryLockedAngle)
        let middle = Escapement.forkAngle(at: time(30 + 1.0 / 6 - Escapement.liftDuration / 2))
        #expect(abs(middle - (PalletFork.exitLockedAngle + PalletFork.entryLockedAngle) / 2) < 0.2 * degree)
    }

    /// The escape wheel recoils a little while the locked stone slides out (less than a degree),
    /// is pushed forward, and drops. Landing, it overshoots the next lock by less than 0.3° and is
    /// pushed back (the entry stone isn't quite deep enough yet: a known limit).
    @Test func escapeWheelRecoilsThenAdvances() {
        var lowest = 0.0, highest = 0.0
        for i in 0...400 {
            let t = time(30 + 1.0 / 6 - Escapement.liftDuration * (1 - Double(i) / 400))
            let advance = (Escapement.trainBeats(at: t) - 36_510 * 6) * Escapement.halfTooth
            lowest = min(lowest, advance)
            highest = max(highest, advance)
        }
        #expect(lowest < -0.1 * degree && lowest > -1 * degree, "recoil \(lowest / degree)°")
        #expect(highest < Escapement.halfTooth + 0.3 * degree, "overshoot \(highest / degree - 12)°")
    }
}

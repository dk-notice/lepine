import Foundation
import Testing
@testable import Movement

@Suite struct GoingTrainTests {
    private func time(_ hour: Double, _ minute: Double, _ second: Double) -> WatchTime {
        WatchTime(secondsSinceMidnight: hour * 3600 + minute * 60 + second)
    }

    /// The angle `arbor` has turned from its phase, as a fraction of a turn in 0..<1, measured
    /// in its own direction.
    private func turns(_ arbor: Arbor, at t: WatchTime) -> Double {
        let direction = GoingTrain.turnsCounterclockwise(arbor) ? 1.0 : -1.0
        let raw = direction * (GoingTrain.angle(of: arbor, at: t) - GoingTrain.phase(of: arbor)) / (2 * .pi)
        let wrapped = raw - raw.rounded(.down)
        return wrapped > 1 - 1e-12 ? 0 : wrapped
    }

    @Test func beatsSixTimesASecond() {
        #expect(GoingTrain.beatCount(at: time(1, 0, 0)) == 21_600)
        #expect(GoingTrain.beatCount(at: time(0, 0, 1)) == 6)
        #expect(GoingTrain.beatCount(at: time(0, 0, 0.99)) == 5)
    }

    @Test func centerWheelTurnsOncePerHour() {
        #expect(Double(GoingTrain.beatsPerTurn(of: .center)) / GoingTrain.beatsPerSecond == 3600)
        #expect(abs(turns(.center, at: time(10, 0, 0))) < 1e-12)
        #expect(abs(turns(.center, at: time(10, 30, 0)) - 0.5) < 1e-12)
        #expect(abs(turns(.center, at: time(11, 0, 0))) < 1e-12)
    }

    @Test func fourthWheelTurnsOncePerMinute() {
        #expect(Double(GoingTrain.beatsPerTurn(of: .fourth)) / GoingTrain.beatsPerSecond == 60)
        #expect(abs(turns(.fourth, at: time(10, 8, 0))) < 1e-12)
        #expect(abs(turns(.fourth, at: time(10, 8, 15)) - 0.25) < 1e-12)
        #expect(abs(turns(.fourth, at: time(10, 9, 0))) < 1e-12)
    }

    /// Half an escape-wheel tooth per beat: 15 teeth, 30 beats a turn.
    @Test func escapeWheelAdvancesHalfAToothPerBeat() {
        #expect(GoingTrain.beatsPerTurn(of: .escape) == 30)
        #expect(GoingTrain.escapeWheel.toothCount == 15)
    }

    /// The small-seconds hand jumps 1° at each beat: 360 beats a turn at 21,600 an hour.
    @Test func fourthWheelStepsOneDegreePerBeat() {
        let before = GoingTrain.angle(of: .fourth, beats: 1000)
        let after = GoingTrain.angle(of: .fourth, beats: 1001)
        #expect(abs((after - before) - 2 * .pi / 360) < 1e-12)
    }

    /// Between beats the escapement holds the train: nothing moves until the next beat, whose
    /// motion takes the last 8.3 ms before it (30.158 … 30.167 here).
    @Test func trainStandsStillBetweenBeats() {
        for arbor in GoingTrain.arbors {
            let early = GoingTrain.angle(of: arbor, at: time(10, 8, 30.01))
            let late = GoingTrain.angle(of: arbor, at: time(10, 8, 30.15))
            let next = GoingTrain.angle(of: arbor, at: time(10, 8, 30.17))
            #expect(early == late, "\(arbor) moved within a beat")
            #expect(late != next, "\(arbor) didn't move at the beat")
        }
    }

    /// Each mesh reverses the direction; the center wheel, fourth wheel and hour wheel carry the
    /// hands, which turn clockwise seen from the dial (counterclockwise from the back).
    @Test func directionsAlternateAtEachMesh() {
        for hand in Hand.allCases {
            #expect(GoingTrain.turnsCounterclockwise(hand.arbor), "\(hand)")
        }
        for m in Watch.meshings {
            #expect(GoingTrain.turnsCounterclockwise(m.driver) != GoingTrain.turnsCounterclockwise(m.driven))
        }
    }

    @Test func pitchRadiusIsModuleTimesTeethOverTwo() {
        let spec = GoingTrain.centerWheel
        #expect(abs(spec.pitchRadius - 0.1474 * 80 / 2) < 1e-12)
    }

    /// Gears mesh properly only at the sum of their pitch radii apart; the modules were chosen
    /// from the measured axes, so this also guards the axes against a typo.
    @Test func meshingWheelsSitAtTheSumOfTheirPitchRadii() {
        for m in Watch.meshings {
            #expect(m.driverGear.module == m.drivenGear.module, "\(m.driver)–\(m.driven): modules differ")
            let distance = (GoingTrain.axis(of: m.driven) - GoingTrain.axis(of: m.driver))
            let apart = (distance * distance).sum().squareRoot()
            let pitchSum = m.driverGear.pitchRadius + m.drivenGear.pitchRadius
            #expect(abs(apart - pitchSum) < 0.005, "\(m.driver)–\(m.driven): \(apart) mm apart, pitch radii add to \(pitchSum)")
        }
    }

    /// At 10:08:30 the minute wheel has done 8.5 minutes of its hour, the seconds wheel half its
    /// minute, and the third wheel (2,700 beats a turn) 360 beats of its turn.
    @Test func anglesAtAChosenTime() {
        let t = time(10, 8, 30)
        #expect(abs(turns(.center, at: t) - 8.5 / 60) < 1e-12)
        #expect(abs(turns(.fourth, at: t) - 0.5) < 1e-12)
        #expect(abs(turns(.third, at: t) - 360.0 / 2700) < 1e-12)
        #expect(abs(turns(.escape, at: t)) < 1e-12)
    }

    /// Every arbor but the barrel turns a whole number of times a day, so nothing jumps at
    /// midnight. (The barrel, once in 5 hours, does: a known limit.)
    @Test func dayIsAWholeNumberOfTurns() {
        let beatsPerDay = Int(WatchTime.secondsPerDay * GoingTrain.beatsPerSecond)
        for arbor in GoingTrain.arbors where arbor != .barrel {
            #expect(beatsPerDay % GoingTrain.beatsPerTurn(of: arbor) == 0, "\(arbor)")
        }
    }

    /// A toothed part's mesh is built at its spec's thickness, but placed by its heights: the two
    /// must agree, or it would stick out of its place.
    @Test func toothedPartsAreAsThickAsTheirSpaceOnTheArbor() {
        for part in Watch.parts {
            switch part.shape {
            case .toothed(let spec):
                #expect(abs(spec.thickness - part.thickness) < 1e-9, "\(part.name)")
            case .hand(let spec):
                #expect(abs(spec.thickness - part.thickness) < 1e-9, "\(part.name)")
            case .round, .outline:
                break
            }
        }
    }
}

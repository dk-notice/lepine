import Foundation
import Testing
@testable import LepineApp

/// Lighting → Moving Light (step 15): the studio's turn over time.
@Suite struct MovingLightTests {
    private let start = Date(timeIntervalSince1970: 1_796_461_710)

    /// Off, the studio stands where it always has.
    @Test func offLeavesTheStudioWhereItWas() {
        var light = MovingLight()
        #expect(light.turn(at: start) == 0)
        light.set(false, at: start)
        #expect(light.turn(at: start + 30) == 0)
    }

    /// On, it starts from there and turns once every `secondsPerTurn`, kept within one turn.
    @Test func onItTurnsOnceAMinuteFromWhenItWasSwitchedOn() {
        var light = MovingLight()
        light.set(true, at: start)
        #expect(light.turn(at: start) == 0)
        let quarter = MovingLight.secondsPerTurn / 4
        #expect(abs(light.turn(at: start + quarter) - .pi / 2) < 1e-5)
        // Switching on again carries on: no jump back.
        light.set(true, at: start + quarter)
        #expect(abs(light.turn(at: start + 2 * quarter) - .pi) < 1e-5)
        // Ten hours and a quarter turn on: still a quarter turn, to within single-float rounding.
        let later = start + 600 * MovingLight.secondsPerTurn + quarter
        #expect(abs(light.turn(at: later) - .pi / 2) < 1e-5)
    }

    /// Off and on again, it starts from the studio's usual place.
    @Test func switchedOffAndOnItStartsAgain() {
        var light = MovingLight()
        light.set(true, at: start)
        light.set(false, at: start + 20)
        #expect(light.turn(at: start + 25) == 0)
        light.set(true, at: start + 30)
        #expect(light.turn(at: start + 30) == 0)
    }
}

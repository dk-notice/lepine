import Testing
@testable import Movement

@Suite struct SampleWheelTests {
    private func angle(_ hour: Double, _ minute: Double, _ second: Double) -> Double {
        SampleWheel.angle(at: WatchTime(secondsSinceMidnight: hour * 3600 + minute * 60 + second))
    }

    @Test func turnsOnceAMinute() {
        #expect(abs(angle(10, 8, 0)) < 1e-9)
        #expect(abs(angle(10, 8, 15) - .pi / 2) < 1e-9)
        #expect(abs(angle(10, 8, 30) - .pi) < 1e-9)
        #expect(abs(angle(10, 8, 59.5) - 2 * .pi * 59.5 / 60) < 1e-9)
        #expect(abs(angle(10, 9, 0)) < 1e-9)
    }

    @Test func pitchRadiusIsModuleTimesTeethOverTwo() {
        let spec = SampleWheel.spec
        #expect(abs(spec.pitchRadius - spec.module * Double(spec.toothCount) / 2) < 1e-12)
        #expect(abs(spec.pitchRadius - 4.2) < 1e-12)
    }
}

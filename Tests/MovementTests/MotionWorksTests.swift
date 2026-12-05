import Testing
@testable import Movement

@Suite struct MotionWorksTests {
    /// The hour hand turns once for twelve turns of the minute hand: 36/12 × 40/10.
    @Test func hourWheelTurnsOnceInTwelveHours() {
        #expect(GoingTrain.beatsPerTurn(of: .hourWheel) == 12 * GoingTrain.beatsPerTurn(of: .center))
        #expect(Double(GoingTrain.beatsPerTurn(of: .hourWheel)) / GoingTrain.beatsPerSecond == 12 * 3600)
    }

    /// The minute wheel turns once in three hours (the cannon pinion's 12 leaves into 36 teeth),
    /// the other way from the center arbor.
    @Test func minuteWheelTurnsOnceInThreeHours() {
        #expect(Double(GoingTrain.beatsPerTurn(of: .minuteWheel)) / GoingTrain.beatsPerSecond == 3 * 3600)
        #expect(!GoingTrain.turnsCounterclockwise(.minuteWheel))
    }

    /// The hour wheel turns round the center arbor's axis, where the hour hand must be.
    @Test func hourWheelSharesTheCenterAxis() {
        #expect(GoingTrain.axis(of: .hourWheel) == GoingTrain.axis(of: .center))
    }
}

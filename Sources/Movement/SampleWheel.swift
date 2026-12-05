/// The single wheel drawn in step 2, before the real going train exists. Step 3 replaces it with
/// the measured train, whose angles come from the beat count through the gear ratios.
public enum SampleWheel {
    /// Roughly the size of the 6497's fourth wheel. All numbers are guesses, not measured: step 3
    /// measures the real ones from the GrabCAD model. 70 teeth with a 7-leaf escape pinion would
    /// give the escape wheel the 10 turns a minute that 18,000 beats an hour needs; also a guess.
    public static let spec = WheelSpec(
        toothCount: 70, module: 0.12, thickness: 0.2, spokeCount: 5, spokeWidth: 0.4,
        rimWidth: 0.45, hubDiameter: 1.6, arborHoleDiameter: 0.5)

    /// Turns once a minute, like the fourth wheel that carries the small-seconds hand, smoothly
    /// for now (step 3 makes it step 5 times a second). Counterclockwise seen from the back (+Z),
    /// which is clockwise seen from the dial, the way the seconds hand turns. Radians, 0 at the
    /// top of each minute.
    public static func angle(at time: WatchTime) -> Double {
        let secondsIntoMinute = time.secondsSinceMidnight.truncatingRemainder(dividingBy: 60)
        return 2 * .pi * secondsIntoMinute / 60
    }
}

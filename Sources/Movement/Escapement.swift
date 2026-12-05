import Foundation

/// The Swiss lever escapement: how the balance, the pallet fork and the escape wheel move at any
/// moment, and so how far the going train has turned. Scripted from the time, not simulated
/// (owner, 2026-12-04), so nothing is carried from frame to frame and the time shown can't drift.
///
/// **The beat.** The balance swings `balanceAmplitude` either side of center, three times a
/// second there and back, passing center six times: once per beat. Only while it is within half
/// the lift angle of center (±22°, about 8.3 ms) does its impulse pin drive the fork across from
/// one banking to the other. The rest of the time the fork rests against a banking and one stone
/// locks a tooth: the train stands still. Each beat's motion is timed to end on the beat itself
/// (`GoingTrain.beatCount(at:)`), so at a whole second the seconds hand points exactly at it.
///
/// **The wheel follows the stones.** The mainspring always pushes the escape wheel forward, so
/// during a beat the wheel stands exactly as far on as the stones let it: the tooth slides off
/// the locking face (and the wheel recoils a little, the locking face being undercut), pushes
/// along the impulse faces, drops free, and lands on the other stone's locking face, half a tooth
/// on. That position is found from the shapes themselves (`wheelAdvance`), for the fork's angle
/// at the moment, rather than drawn as a curve: whatever the stones' shapes, the teeth can't pass
/// through them.
///
/// Terms (balance, lift angle, lock, impulse, drop, banking): `docs/features/escapement.md`.
public enum Escapement {
    /// Either side of center, a healthy swing for a wound mainspring (270–300° in the research
    /// brief, `reference/research/`).
    public static let balanceAmplitude = 280 * Double.pi / 180
    /// ETA CT 6497-2: 44°. The fork moves while the balance is within half of it of center.
    public static let liftAngle = 44 * Double.pi / 180
    /// One swing there and back per two beats: 3 Hz on the 6497-2.
    public static let balanceFrequency = GoingTrain.beatsPerSecond / 2
    /// How long the balance takes to cross the lift angle, in seconds: 8.3 ms.
    public static let liftDuration = 2 * asin(liftAngle / 2 / balanceAmplitude) / (2 * .pi * balanceFrequency)

    /// The balance's angle at `time`, radians, positive counterclockwise seen from the back. It
    /// passes center (moving counterclockwise before an even beat, clockwise before an odd one)
    /// half a lift before each beat.
    public static func balanceAngle(at time: WatchTime) -> Double {
        balanceAmplitude * sin(2 * .pi * balanceFrequency * (time.secondsSinceMidnight + liftDuration / 2))
    }

    /// The fork's angle at `time`: the lever's direction (`PalletFork`).
    public static func forkAngle(at time: WatchTime) -> Double {
        guard let lift = lift(at: time) else { return banking(after: GoingTrain.beatCount(at: time)) }
        return forkAngle(during: lift)
    }

    /// How many beats the train has turned through at `time`, fractions included: a whole number
    /// while the train is locked, and during a beat the escape wheel's advance in half-teeth
    /// (slightly negative while it recoils). Every arbor's angle comes from this
    /// (`GoingTrain.angle(of:at:)`).
    public static func trainBeats(at time: WatchTime) -> Double {
        guard let lift = lift(at: time) else { return GoingTrain.beatCount(at: time) }
        return lift.beat - 1 + wheelAdvance(fromBeat: lift.beat - 1, forkAngle: forkAngle(during: lift)) / halfTooth
    }

    // MARK: - The lift

    /// A moment while the balance crosses the lift angle: the beat that lift will complete, and
    /// how far through it the balance is, 0 at the start and 1 at the end.
    struct Lift {
        var beat: Double
        var progress: Double
    }

    /// The lift under way at `time`, or nil while the train is locked.
    static func lift(at time: WatchTime) -> Lift? {
        let t = time.secondsSinceMidnight
        let beat = (t * GoingTrain.beatsPerSecond).rounded(.up)
        let sinceCenter = t - beat / GoingTrain.beatsPerSecond + liftDuration / 2
        guard sinceCenter > -liftDuration / 2, sinceCenter < liftDuration / 2 else { return nil }
        // The balance's angle from center in the direction it is swinging, over half the lift.
        let swing = balanceAmplitude * sin(2 * .pi * balanceFrequency * sinceCenter) / (liftAngle / 2)
        return Lift(beat: beat, progress: min(max((swing + 1) / 2, 0), 1))
    }

    /// The impulse pin carries the fork across in step with the balance, so the fork's angle is
    /// a straight blend between the two bankings by the lift's progress.
    static func forkAngle(during lift: Lift) -> Double {
        let from = banking(after: lift.beat - 1), to = banking(after: lift.beat)
        return from + (to - from) * lift.progress
    }

    /// The fork's angle after a beat: the exit stone locks after even beats (midnight's
    /// included), the entry stone after odd ones.
    static func banking(after beat: Double) -> Double {
        beat.truncatingRemainder(dividingBy: 2) == 0 ? PalletFork.exitLockedAngle : PalletFork.entryLockedAngle
    }

    // MARK: - The escape wheel against the stones

    /// The escape wheel turns half a tooth per beat: 12°.
    static let halfTooth = Double.pi / Double(GoingTrain.escapeWheel.toothCount)

    /// Where, after beat 0, a toe stands as its heel rests on the exit stone's locking face:
    /// radians counterclockwise round the escape wheel's axis. Found by searching for that contact
    /// with the fork at its exit banking; `EscapementTests` checks it.
    static let lockedToeAngle = 22.1127 * Double.pi / 180

    /// Added to the escape arbor's angle to place the wheel's teeth: the club teeth work the
    /// stones, not another gear, so they are set by where the stones lock them. Tooth 0's toe
    /// points along +X in the wheel's own frame (`WheelShape`).
    public static let wheelMounting = lockedToeAngle - GoingTrain.phase(of: .escape)

    /// How far the escape wheel stands past where it rested after `beat`, radians in its own
    /// direction of turning, with the fork at `forkAngle` on its way from the banking it left.
    ///
    /// The fork is walked from that banking to `forkAngle` in steps of at most half a degree, and
    /// at each step the wheel settles against the stones (`settle`). Walking keeps track of
    /// which gap between the teeth each stone is in: a search from rest alone would sometimes find
    /// the tooth behind a stone instead of the one ahead. Everything starts again from the
    /// banking each time, so nothing is carried between frames.
    static func wheelAdvance(fromBeat beat: Double, forkAngle: Double) -> Double {
        let from = banking(after: beat)
        let rest = GoingTrain.angle(of: .escape, beats: beat) + wheelMounting
        let steps = max(1, Int((abs(forkAngle - from) / forkStep).rounded(.up)))
        var advance = 0.0
        for i in 1...steps {
            let fork = from + (forkAngle - from) * Double(i) / Double(steps)
            advance = settle(advance, restAngle: rest, stones: PalletFork.stones(at: fork))
        }
        return advance
    }

    static let forkStep = 0.5 * Double.pi / 180

    /// From `advance`, the wheel moves as the stones allow: back out of a stone that has moved
    /// into a tooth (recoil), or forward until a tooth meets a stone. Forward in quarter-degree
    /// steps (thinner than any tooth or stone), back in twentieths of a degree, then halved down
    /// to well under a millionth of a degree.
    private static func settle(_ advance: Double, restAngle: Double, stones: [[SIMD2<Double>]]) -> Double {
        func blocked(_ advance: Double) -> Bool {
            toothTips(wheelAngle: restAngle - advance).contains { tooth in
                stones.contains { FlatOverlap.overlap(tooth, $0) }
            }
        }
        var free = advance, stuck = advance
        // Neither search can run out while the stones are set as `EscapementTests` checks; if a
        // change breaks that, debug builds stop here rather than draw teeth through stones.
        if blocked(advance) {
            let back = 0.05 * Double.pi / 180
            repeat {
                free -= back
                guard free > advance - halfTooth else {
                    assertionFailure("the escape wheel can't back out of a stone")
                    return advance
                }
            } while blocked(free)
        } else {
            let forward = 0.25 * Double.pi / 180
            repeat {
                free = stuck
                stuck += forward
                guard stuck < advance + 2 * halfTooth else {
                    assertionFailure("no stone stops the escape wheel")
                    return free
                }
            } while !blocked(stuck)
        }
        for _ in 0..<32 {
            let middle = (free + stuck) / 2
            if blocked(middle) { stuck = middle } else { free = middle }
        }
        return free
    }

    /// The tip (`ClubTooth.tip`, closed across its root) of each tooth on the fork's side of the
    /// wheel, placed in the plate's frame, with the wheel's own frame turned to `wheelAngle`. The
    /// stones never reach down into the gullets, nor more than 50° either side of the line from
    /// the escape axis to the pallet arbor, so these are all a stone can meet; 90° leaves room.
    static func toothTips(wheelAngle: Double) -> [[SIMD2<Double>]] {
        guard case .clubTooth(let tooth) = GoingTrain.escapeWheel.form else {
            preconditionFailure("the escape wheel has club teeth")
        }
        let axis = GoingTrain.axis(of: .escape)
        let towardsFork = PalletFork.pivot - axis
        let forkSide = atan2(towardsFork.y, towardsFork.x)
        let count = GoingTrain.escapeWheel.toothCount
        return (0..<count).compactMap { k in
            let toe = wheelAngle + 2 * .pi * Double(k) / Double(count)
            let fromFork = remainder(toe - forkSide, 2 * .pi)
            guard abs(fromFork) < .pi / 2 else { return nil }
            return tooth.tip.map { axis + $0.radius * SIMD2(cos(toe + $0.angle), sin(toe + $0.angle)) }
        }
    }
}

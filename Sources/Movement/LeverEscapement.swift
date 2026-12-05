import Foundation

/// The Swiss lever escapement of a calibre: how its balance, pallet fork and escape wheel move at
/// any moment, and so how far its going train has turned. Scripted from the time, not simulated
/// (owner, 2026-12-04), so nothing is carried from frame to frame and the time shown can't drift.
/// The rules are the same for any calibre; the numbers (rate, swing, stones, bankings, the
/// balance's and fork's places) are its own. The ETA 6497's: `Escapement`, `PalletFork`,
/// `Balance`.
///
/// **The beat.** The balance swings `balanceAmplitude` either side of center, `beatsPerSecond / 2`
/// times a second there and back, passing center once per beat. Only while it is within half
/// the lift angle of center (±22° on the 6497, about 8.3 ms) does its impulse pin drive the fork
/// across from one banking to the other (`forkAngle(drivenAt:)`). The rest of the time the fork
/// rests against a banking and one stone locks a tooth: the train stands still. Each beat's motion
/// is timed to end on the beat itself (`beatCount(at:)`), so at a whole second the seconds hand
/// points exactly at it.
///
/// **The wheel follows the stones.** The mainspring always pushes the escape wheel forward, so
/// during a beat the wheel stands exactly as far on as the stones let it: the tooth slides off
/// the locking face (and the wheel recoils a little, the locking face being undercut), pushes
/// along the impulse faces, drops free, and lands on the other stone's locking face, half a tooth
/// on. That position is found from the shapes themselves (`wheelAdvance`), for the fork's angle
/// at the moment, rather than drawn as a curve: whatever the stones' shapes, the teeth can't pass
/// through them.
///
/// Positions are in the frame the escapement's arbors are placed in (`Placement`): the main
/// plate's for the 6497. Terms (balance, lift angle, lock, impulse, drop, banking):
/// `docs/features/escapement.md`.
public struct LeverEscapement: Sendable {
    public struct Fork: Sendable {
        public var arbor: Arbor
        /// Where the pallet arbor crosses the plate.
        public var pivot: SIMD2<Double>
        /// The fork's angle against each banking: at the first the exit stone locks a tooth, at
        /// the second the entry stone.
        public var exitLockedAngle: Double
        public var entryLockedAngle: Double
        /// Corners counterclockwise in the fork's frame (its arbor at the origin, +X along the
        /// lever): the inner end's two (the locking corner first), then the outer end's.
        public var entryStone: [SIMD2<Double>]
        public var exitStone: [SIMD2<Double>]
    }

    public struct BalanceWheel: Sendable {
        public var arbor: Arbor
        public var axis: SIMD2<Double>
        /// The impulse pin's direction with the balance at rest, radians in the plate's frame.
        public var restAngle: Double
        /// The impulse pin's center, mm from the balance's axis.
        public var impulsePinRadius: Double
        /// Either side of center.
        public var amplitude: Double
    }

    public let beatsPerSecond: Double
    /// The fork moves while the balance is within half of it of center.
    public let liftAngle: Double
    public let train: GearTrain
    public let escapeArbor: Arbor
    /// Its teeth must be club teeth (`WheelSpec.Form.clubTooth`).
    public let escapeWheel: WheelSpec
    public let fork: Fork
    public let balance: BalanceWheel
    /// Where, after beat 0, a toe stands as its heel rests on the exit stone's locking face:
    /// radians counterclockwise round the escape wheel's axis. Found by searching for that
    /// contact with the fork at its exit banking.
    public let lockedToeAngle: Double

    public init(beatsPerSecond: Double, liftAngle: Double, train: GearTrain, escapeArbor: Arbor,
                escapeWheel: WheelSpec, fork: Fork, balance: BalanceWheel, lockedToeAngle: Double) {
        self.beatsPerSecond = beatsPerSecond
        self.liftAngle = liftAngle
        self.train = train
        self.escapeArbor = escapeArbor
        self.escapeWheel = escapeWheel
        self.fork = fork
        self.balance = balance
        self.lockedToeAngle = lockedToeAngle
        // Worked out once: the escape wheel's search uses them thousands of times a beat.
        liftDuration = 2 * asin(liftAngle / 2 / balance.amplitude) / (2 * .pi * (beatsPerSecond / 2))
        halfTooth = Double.pi / Double(escapeWheel.toothCount)
        wheelMounting = lockedToeAngle - train.phase(of: escapeArbor)
        escapeAxis = train.axis(of: escapeArbor)
    }

    public var balanceAmplitude: Double { balance.amplitude }
    /// One swing there and back per two beats.
    public var balanceFrequency: Double { beatsPerSecond / 2 }
    /// How long the balance takes to cross the lift angle, in seconds.
    public let liftDuration: Double

    /// Whole beats since midnight on the dial: the train is locked between beats, and each beat's
    /// motion ends on the beat.
    public func beatCount(at time: WatchTime) -> Double {
        (time.secondsSinceMidnight * beatsPerSecond).rounded(.down)
    }

    /// The balance's angle at `time`, radians, positive counterclockwise seen from the back. It
    /// passes center (moving counterclockwise before an even beat, clockwise before an odd one)
    /// half a lift before each beat.
    public func balanceAngle(at time: WatchTime) -> Double {
        balanceAmplitude * sin(2 * .pi * balanceFrequency * (time.secondsSinceMidnight + liftDuration / 2))
    }

    /// The fork's angle at `time`: the lever's direction.
    public func forkAngle(at time: WatchTime) -> Double {
        guard let lift = lift(at: time) else { return banking(after: beatCount(at: time)) }
        return forkAngle(during: lift)
    }

    /// How many beats the train has turned through at `time`, fractions included: a whole number
    /// while the train is locked, and during a beat the escape wheel's advance in half-teeth
    /// (slightly negative while it recoils). Every geared arbor's angle comes from this.
    public func trainBeats(at time: WatchTime) -> Double {
        guard let lift = lift(at: time) else { return beatCount(at: time) }
        return lift.beat - 1 + wheelAdvance(fromBeat: lift.beat - 1, forkAngle: forkAngle(during: lift)) / halfTooth
    }

    // MARK: - The balance and the fork

    /// Where the impulse pin's center is, with the balance swung `angle` from rest
    /// (counterclockwise seen from the back).
    public func impulsePin(at angle: Double) -> SIMD2<Double> {
        let a = balance.restAngle + angle
        return balance.axis + balance.impulsePinRadius * SIMD2(cos(a), sin(a))
    }

    /// The fork's angle while the impulse pin drives it: the notch's center line runs through
    /// the pin's center, so the fork points from its arbor at the pin. Meaningful within half the
    /// lift angle of rest, where it runs from the entry banking to the exit banking.
    public func forkAngle(drivenAt angle: Double) -> Double {
        let toPin = impulsePin(at: angle) - fork.pivot
        return atan2(toPin.y, toPin.x)
    }

    /// Both stones placed in the plate's frame for a fork at `angle`.
    func stones(at angle: Double) -> [[SIMD2<Double>]] {
        let c = cos(angle), s = sin(angle)
        return [fork.entryStone, fork.exitStone].map { stone in
            stone.map { fork.pivot + SIMD2($0.x * c - $0.y * s, $0.x * s + $0.y * c) }
        }
    }

    // MARK: - The lift

    /// A moment while the balance crosses the lift angle: the beat that lift will complete, and
    /// the balance's angle, within half the lift angle.
    struct Lift {
        var beat: Double
        var balanceAngle: Double
    }

    /// The lift under way at `time`, or nil while the train is locked.
    func lift(at time: WatchTime) -> Lift? {
        let t = time.secondsSinceMidnight
        let beat = (t * beatsPerSecond).rounded(.up)
        let sinceCenter = t - beat / beatsPerSecond + liftDuration / 2
        guard sinceCenter > -liftDuration / 2, sinceCenter < liftDuration / 2 else { return nil }
        let half = liftAngle / 2
        return Lift(beat: beat, balanceAngle: min(max(balanceAngle(at: time), -half), half))
    }

    /// The impulse pin carries the fork across: the fork points at the pin, from the entry
    /// banking to the exit banking (`forkAngle(drivenAt:)`).
    func forkAngle(during lift: Lift) -> Double {
        forkAngle(drivenAt: lift.balanceAngle)
    }

    /// The fork's angle after a beat: the exit stone locks after even beats (midnight's
    /// included), the entry stone after odd ones.
    func banking(after beat: Double) -> Double {
        beat.truncatingRemainder(dividingBy: 2) == 0 ? fork.exitLockedAngle : fork.entryLockedAngle
    }

    // MARK: - The escape wheel against the stones

    /// The escape wheel turns half a tooth per beat.
    let halfTooth: Double
    let escapeAxis: SIMD2<Double>

    /// Added to the escape arbor's angle to place the wheel's teeth: the club teeth work the
    /// stones, not another gear, so they are set by where the stones lock them. Tooth 0's toe
    /// points along +X in the wheel's own frame (`WheelShape`).
    public let wheelMounting: Double

    /// How far the escape wheel stands past where it rested after `beat`, radians in its own
    /// direction of turning, with the fork at `forkAngle` on its way from the banking it left.
    ///
    /// The fork is walked from that banking to `forkAngle` in steps of at most half a degree, and
    /// at each step the wheel settles against the stones (`settle`). Walking keeps track of
    /// which gap between the teeth each stone is in: a search from rest alone would sometimes find
    /// the tooth behind a stone instead of the one ahead. Everything starts again from the
    /// banking each time, so nothing is carried between frames.
    func wheelAdvance(fromBeat beat: Double, forkAngle: Double) -> Double {
        let from = banking(after: beat)
        let rest = train.angle(of: escapeArbor, beats: beat) + wheelMounting
        let steps = max(1, Int((abs(forkAngle - from) / Self.forkStep).rounded(.up)))
        var advance = 0.0
        for i in 1...steps {
            let fork = from + (forkAngle - from) * Double(i) / Double(steps)
            advance = settle(advance, restAngle: rest, stones: stones(at: fork))
        }
        return advance
    }

    static let forkStep = 0.5 * Double.pi / 180

    /// From `advance`, the wheel moves as the stones allow: back out of a stone that has moved
    /// into a tooth (recoil), or forward until a tooth meets a stone. Forward in quarter-degree
    /// steps (thinner than any tooth or stone), back in twentieths of a degree, then halved down
    /// to well under a millionth of a degree.
    private func settle(_ advance: Double, restAngle: Double, stones: [[SIMD2<Double>]]) -> Double {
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
    func toothTips(wheelAngle: Double) -> [[SIMD2<Double>]] {
        guard case .clubTooth(let tooth) = escapeWheel.form else {
            preconditionFailure("the escape wheel has club teeth")
        }
        let axis = escapeAxis
        let towardsFork = fork.pivot - axis
        let forkSide = atan2(towardsFork.y, towardsFork.x)
        let count = escapeWheel.toothCount
        return (0..<count).compactMap { k in
            let toe = wheelAngle + 2 * .pi * Double(k) / Double(count)
            let fromFork = remainder(toe - forkSide, 2 * .pi)
            guard abs(fromFork) < .pi / 2 else { return nil }
            return tooth.tip.map { axis + $0.radius * SIMD2(cos(toe + $0.angle), sin(toe + $0.angle)) }
        }
    }
}

import Foundation

/// The pallet fork: the lever that rocks between two banking positions, letting the escape wheel
/// forward half a tooth each time. Its two arms carry the ruby pallet stones, the **entry** stone
/// (which the teeth reach first) and the **exit** stone, which take turns locking a tooth; its
/// lever ends in the **notch** between two **horns**, where the balance's impulse pin will engage
/// it (`Balance`). Under the notch, the **guard pin** keeps the fork against its banking between
/// beats (it would meet the balance's safety roller). How it moves: `Escapement`. Terms: `docs/how-it-works.md`.
///
/// **Frame.** The fork's parts are given in its own frame: the pallet arbor's axis at the origin,
/// +X along the lever towards the notch. The fork's angle (`Escapement.forkAngle(at:)`) is the
/// lever's direction, counterclockwise from +X seen from the back.
///
/// **Sources.** Pivot, heights and the stones measured from the GrabCAD model (parts 15, 16 and
/// 17 in its VRML export, the fork drawn at 43.26°). The lever, horns, notch and arms are drawn
/// from a few of its dimensions rather than traced. The stones are set slightly differently from
/// the model so the escapement works with this escape wheel (see `entryStone`).
public enum PalletFork {
    /// Where the pallet arbor crosses the plate (measured). It lies on the line from the escape
    /// wheel's axis to the balance's (`Balance.axis`), as in any straight-line lever escapement.
    public static let pivot: SIMD2<Double> = [7.0844, -7.8054]

    /// The fork's angle against each banking. At the first the exit stone locks a tooth, at the
    /// second the entry stone: 13.71° apart. Chosen with the stone positions so each swing lets the
    /// escape wheel on exactly half a tooth (checked by `EscapementTests`); the model's fork sits at
    /// 43.26°, 0.9° short of the exit banking.
    public static let exitLockedAngle = 42.3733 * Double.pi / 180
    public static let entryLockedAngle = 56.0834 * Double.pi / 180

    // MARK: - Stones

    /// Corners counterclockwise, fork frame: first the two of the inner end, which works the teeth
    /// (the locking corner first), then the two of the outer end, held in the arm. Measured from the model, then moved 3.37° round the escape wheel's axis (0.2 mm) and
    /// 0.006 mm along its length. As modeled, its locking face met the tooth after 9.8° of the
    /// wheel's turn, not 12°, so the drop never landed on a locking face; no small change of the
    /// fork's banking alone fixed that.
    public static let entryStone: [SIMD2<Double>] = [
        [-0.8308, 1.5195], [-0.8691, 1.1781], [0.4630, 1.4912], [0.3906, 1.8029],
    ]
    /// As `entryStone`; moved 0.93° round the escape wheel and drawn 0.063 mm out of its arm,
    /// which makes the lock shallower and both swings equal.
    public static let exitStone: [SIMD2<Double>] = [
        [-0.8642, -1.7713], [-1.1678, -1.9172], [-0.2289, -2.8949], [0.0019, -2.6733],
    ]

    /// Both stones placed in the plate's frame for a fork at `angle`.
    static func stones(at angle: Double) -> [[SIMD2<Double>]] {
        let c = cos(angle), s = sin(angle)
        return [entryStone, exitStone].map { stone in
            stone.map { pivot + SIMD2($0.x * c - $0.y * s, $0.x * s + $0.y * c) }
        }
    }

    // MARK: - Body

    /// The lever, from the hub to the horns, with the notch between them: 0.545 mm wide, from
    /// 3.667 mm out (measured), the horns reaching 4.389 mm (measured); the lever about 0.4 mm
    /// wide along its length (measured near the hub). Where the head starts widening (3.2 and
    /// 3.55 mm out) is chosen by eye to resemble the model.
    ///
    /// The notch's walls run straight only as far as the impulse pin needs them; from there the
    /// horns' inner edges flare out along the path the pin takes as it leaves the notch with the
    /// fork against a banking, 0.03 mm clear of it (found by sweeping the pin round its whole
    /// swing; `BalanceClearanceTests` checks it). Each horn is 0.13 mm wide at its tip. The +Y
    /// horn flares more, the bankings lying to one side of the line of centers.
    static let lever: [SIMD2<Double>] = [
        [0.3, -0.25], [3.2, -0.2], [3.55, -0.7], [4.389, -0.753],
        [4.389, -0.623], [4.35, -0.608], [4.3, -0.581], [4.25, -0.551], [4.2, -0.518], [4.15, -0.481],
        [4.1, -0.438], [4.05, -0.397], [4.0, -0.346], [3.95, -0.291], [3.9, -0.2725], [3.667, -0.2725],
        [3.667, 0.2725], [3.85, 0.2725], [3.9, 0.34], [3.95, 0.402], [4.0, 0.458], [4.05, 0.51],
        [4.1, 0.556], [4.15, 0.595], [4.2, 0.633], [4.25, 0.668], [4.3, 0.701], [4.35, 0.729], [4.389, 0.742],
        [4.389, 0.872], [3.55, 0.7], [3.2, 0.2], [0.3, 0.25],
    ]

    /// The guard pin, under the lever along its center line, 0.12 mm wide, its tip 4.25 mm out
    /// (chosen): 0.065 and 0.13 mm from the safety roller's edge at the two bankings, inside its
    /// crescent during the lift (`BalanceClearanceTests`). A flat tongue here, standing for the
    /// model's round guard pin.
    static let guardPin: [SIMD2<Double>] = [[3.3, -0.06], [4.25, -0.06], [4.25, 0.06], [3.3, 0.06]]
    /// The jaws at the end of an arm: a slot gripping the stone's outer half, open towards the
    /// escape wheel, with 0.13 mm of steel either side and 0.15 mm behind (proportions read off
    /// the model's fork). Built from the stone's corners, so it follows the stone.
    static func jaws(holding stone: [SIMD2<Double>]) -> [SIMD2<Double>] {
        let frame = StoneFrame(stone)
        let slotStart = frame.length * 0.45, back = frame.length + 0.15
        let half = frame.halfWidth, outside = frame.halfWidth + 0.13
        return [
            [slotStart, -outside], [back, -outside], [back, outside], [slotStart, outside],
            [slotStart, half], [frame.length, half], [frame.length, -half], [slotStart, -half],
        ].map(frame.point)
    }

    /// A bar 0.4 mm wide (chosen) from the hub to the back of the jaws holding `stone`.
    static func arm(to stone: [SIMD2<Double>]) -> [SIMD2<Double>] {
        let frame = StoneFrame(stone)
        let end = frame.point([frame.length + 0.15, 0])
        let across = 0.2 * SIMD2(-end.y, end.x) / (end * end).sum().squareRoot()
        return [-across, end - across, end + across, across]
    }

    /// A stone's own frame: from the middle of its inner end, s along its length, t across it.
    private struct StoneFrame {
        var origin: SIMD2<Double>, along: SIMD2<Double>, across: SIMD2<Double>
        var length: Double, halfWidth: Double

        init(_ stone: [SIMD2<Double>]) {
            let origin = (stone[0] + stone[1]) / 2
            let toOuter = (stone[2] + stone[3]) / 2 - origin
            let along = toOuter / (toOuter * toOuter).sum().squareRoot()
            let across = SIMD2(-along.y, along.x)
            self.origin = origin
            self.along = along
            self.across = across
            length = stone.map { (($0 - origin) * along).sum() }.max()!
            halfWidth = stone.map { abs((($0 - origin) * across).sum()) }.max()! + 0.005
        }

        func point(_ st: SIMD2<Double>) -> SIMD2<Double> { origin + st.x * along + st.y * across }
    }

    /// The model's fork is 0.25 mm thick at z −1.30 … −1.05, which would cut 0.05 mm into the
    /// escape wheel (top at −1.25); here it is raised to clear it. The stones keep the model's
    /// heights, reaching down past the wheel's.
    static let bodyBottom = -1.22, bodyTop = -0.97

    public static let parts: [TrainPart] = [
        TrainPart("fork lever", on: .palletFork, .outline(lever), .steel, from: bodyBottom, to: bodyTop),
        TrainPart("fork entry arm", on: .palletFork, .outline(arm(to: entryStone)), .steel, from: bodyBottom, to: bodyTop),
        TrainPart("fork entry jaws", on: .palletFork, .outline(jaws(holding: entryStone)), .steel, from: bodyBottom, to: bodyTop),
        TrainPart("fork exit arm", on: .palletFork, .outline(arm(to: exitStone)), .steel, from: bodyBottom, to: bodyTop),
        TrainPart("fork exit jaws", on: .palletFork, .outline(jaws(holding: exitStone)), .steel, from: bodyBottom, to: bodyTop),
        // Under the lever, at the safety roller's height; clear of the impulse pin (bottom −1.2).
        TrainPart("guard pin", on: .palletFork, .outline(guardPin), .steel, from: -1.45, to: bodyBottom),
        TrainPart("fork hub", on: .palletFork, .round(radius: 0.6, holeRadius: 0), .steel, from: bodyBottom, to: bodyTop),
        // Measured: 0.12 mm pivots at the ends, 0.3 mm at most between; one radius here. Its top
        // lowered from the model's −0.30 to clear the balance's rim, which passes over it.
        TrainPart("pallet arbor", on: .palletFork, .round(radius: 0.2, holeRadius: 0), .steel, from: -2.3, to: -0.35),
        TrainPart("entry stone", on: .palletFork, .outline(entryStone), .ruby, from: -1.55, to: -1.05),
        TrainPart("exit stone", on: .palletFork, .outline(exitStone), .ruby, from: -1.55, to: -1.05),
    ]
}

import Foundation

/// The pallet fork: the lever that rocks between two banking positions, letting the escape wheel
/// forward half a tooth each time. Its two arms carry the ruby pallet stones, the **entry** stone
/// (which the teeth reach first) and the **exit** stone, which take turns locking a tooth; its
/// lever ends in the **notch** between two **horns**, where the balance's impulse pin will engage
/// it (step 5b). How it moves: `Escapement`. Terms: `docs/how-it-works.md`.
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
    /// wheel's axis to the balance's (step 5b), as in any straight-line lever escapement.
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
    /// 3.667 to 4.389 mm out (measured); horn tips 0.629 mm either side of the center line
    /// (measured); the lever about 0.4 mm wide along its length (measured near the hub). Where
    /// the head starts widening (3.2 and 3.55 mm out) and its 0.66 mm half-width are chosen by
    /// eye to resemble the model.
    static let lever: [SIMD2<Double>] = [
        [0.3, -0.25], [3.2, -0.2], [3.55, -0.66], [4.389, -0.629], [4.389, -0.2725], [3.667, -0.2725],
        [3.667, 0.2725], [4.389, 0.2725], [4.389, 0.629], [3.55, 0.66], [3.2, 0.2], [0.3, 0.25],
    ]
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
        TrainPart("fork hub", on: .palletFork, .round(radius: 0.6, holeRadius: 0), .steel, from: bodyBottom, to: bodyTop),
        // Measured: 0.12 mm pivots at the ends, 0.3 mm at most between; one radius here.
        TrainPart("pallet arbor", on: .palletFork, .round(radius: 0.2, holeRadius: 0), .steel, from: -2.3, to: -0.3),
        TrainPart("entry stone", on: .palletFork, .outline(entryStone), .ruby, from: -1.55, to: -1.05),
        TrainPart("exit stone", on: .palletFork, .outline(exitStone), .ruby, from: -1.55, to: -1.05),
    ]
}

import Foundation

/// The balance: the wheel that swings back and forth on its staff, timing the watch, and the
/// rollers under it that work the pallet fork. Its angle comes from `Escapement.balanceAngle(at:)`;
/// the hairspring that swings it back is `Hairspring`.
///
/// **Rollers.** The **roller table** carries the **impulse pin**, a ruby that hangs down into the
/// fork's notch. While the balance is within half the lift angle of center the pin carries the
/// fork across from one banking to the other (`forkAngle(drivenAt:)`). Under it the smaller
/// **safety roller** has a **crescent** cut in its edge: the fork's guard pin passes through the
/// crescent during the lift, and the rest of the time the roller's edge stops the fork from
/// leaving its banking. Terms: `docs/how-it-works.md`.
///
/// **Frame.** The balance's own frame has +X pointing at the impulse pin. The arbor's angle is
/// `restAngle` plus the balance's swing.
///
/// **Sources.** Axis, heights and radii measured from the GrabCAD model (parts 34 to 38 in its
/// VRML export). The impulse pin is set further out than modeled (see `impulsePinRadius`).
public enum Balance {
    /// Where the balance staff crosses the plate (measured). On the line through the escape
    /// wheel's axis and the pallet arbor, 5.095 mm from the pallet arbor.
    public static let axis: SIMD2<Double> = [10.3630, -3.9050]

    /// The direction of the impulse pin with the balance at rest (swing 0), radians in the
    /// plate's frame: 2.58° off the line from the balance's axis to the pallet arbor
    /// (−130.05°). Fitted with `impulsePinRadius` so the pin carries the fork exactly from one
    /// banking to the other across ±22°; the bankings are 0.85° to one side of the line of
    /// centers (they were fitted to the reset stones, step 5a), so the balance is too.
    public static let restAngle = -127.46639 * Double.pi / 180

    /// The impulse pin's center, mm from the balance's axis. The model has it at 1.04 mm, where
    /// it would sweep the fork through only 10.8° across the lift; this fork swings 13.7°
    /// between its bankings (step 5a), which needs 1.262 mm.
    public static let impulsePinRadius = 1.26220

    /// Where the impulse pin's center is, in the plate's frame, with the balance swung `angle`
    /// from rest (counterclockwise seen from the back).
    public static func impulsePin(at angle: Double) -> SIMD2<Double> {
        let a = restAngle + angle
        return axis + impulsePinRadius * SIMD2(cos(a), sin(a))
    }

    /// The fork's angle while the impulse pin drives it: the notch's center line runs through
    /// the pin's center, so the fork points from its arbor at the pin. Meaningful within ±22° of
    /// rest, where it runs from the entry banking (−22°) to the exit banking (+22°).
    public static func forkAngle(drivenAt angle: Double) -> Double {
        let toPin = impulsePin(at: angle) - PalletFork.pivot
        return atan2(toPin.y, toPin.x)
    }

    // MARK: - Parts

    /// The impulse pin's outline in the balance's frame: an oval 0.49 mm across the radius and
    /// 0.31 mm along it (the model's pin is D-shaped, 0.487 × 0.312; measured), 0.055 mm narrower
    /// than the fork's notch.
    static let impulsePinOutline: [SIMD2<Double>] = (0..<32).map { k in
        let u = 2 * Double.pi * Double(k) / 32
        return [impulsePinRadius + 0.155 * cos(u), 0.245 * sin(u)]
    }

    /// The safety roller's edge (radius 0.916 mm, measured) with its crescent: a notch of
    /// radius 0.25 mm centered on the edge in line with the impulse pin, wide enough for the
    /// guard pin to pass through during the lift (0.17 mm needed, found by sweeping the guard
    /// pin's path; `BalanceClearanceTests` checks it).
    static let safetyRoller: [SIMD2<Double>] = {
        let radius = 0.916, notch = 0.25
        // Where the notch's circle crosses the edge, as angles round each circle.
        let edgeHalf = 2 * asin(notch / (2 * radius))
        let notchHalf = Double.pi / 2 - edgeHalf / 2
        let edge = (0...120).map { k -> SIMD2<Double> in
            let a = edgeHalf + (2 * .pi - 2 * edgeHalf) * Double(k) / 120
            return [radius * cos(a), radius * sin(a)]
        }
        // The notch, walked clockwise round its own center so the material stays on the left.
        let cut = (1..<24).map { k -> SIMD2<Double> in
            let a = .pi + notchHalf - 2 * notchHalf * Double(k) / 24
            return [radius + notch * cos(a), notch * sin(a)]
        }
        return edge + cut
    }()

    /// One of the wheel's three arms, in the balance's frame along +X, from the hub (1.25 mm) to
    /// the rim (6.05 mm; both chosen, see `parts`). Narrow in the middle and flared at both ends, like the model's arms:
    /// their widths at 1.5, 2, 3, 4, 5 and 5.9 mm out are 1.50, 1.05, 0.68, 0.77, 1.18 and 1.90
    /// mm (measured); both ends follow the circles they meet so no gap shows.
    static let arm: [SIMD2<Double>] = {
        let halfWidths: [(r: Double, w: Double)] = [
            (1.5, 0.75), (2.0, 0.52), (3.0, 0.34), (4.0, 0.38), (5.0, 0.59), (5.9, 0.95),
        ]
        func arc(radius: Double, halfWidth: Double, reversed: Bool) -> [SIMD2<Double>] {
            let half = asin(halfWidth / radius)
            return (0...8).map { k in
                let a = (reversed ? half : -half) + (reversed ? -1 : 1) * 2 * half * Double(k) / 8
                return SIMD2(radius * cos(a), radius * sin(a))
            }
        }
        let hub = 1.25, rim = 6.05
        let lower = halfWidths.map { SIMD2($0.r, -$0.w) }
        let upper = halfWidths.reversed().map { SIMD2($0.r, $0.w) }
        // Counterclockwise: out along the lower side, across the rim, back along the upper side,
        // across the hub.
        return lower + arc(radius: rim, halfWidth: 1.05, reversed: false) + upper
            + arc(radius: hub, halfWidth: 0.85, reversed: true)
    }()

    static func arm(at angle: Double) -> [SIMD2<Double>] {
        arm.map { SIMD2($0.x * cos(angle) - $0.y * sin(angle), $0.x * sin(angle) + $0.y * cos(angle)) }
    }

    /// Bottom to top (measured): pivot, safety roller, impulse pin, roller table, the staff's
    /// seat, the wheel (hub, arms, rim), the hairspring's collet, pivot. The hub's radius (1.25)
    /// and the rim's inner radius (6.05) are chosen between measured samples: the model is solid
    /// at 1.0 and 6.2 mm and shows arms at 1.5 and 5.9 mm. The rim measures 6.365
    /// mm at its faces and 6.665 mm at its rounded edge; it is drawn at the larger, which is what
    /// must clear the other parts.
    public static let parts: [TrainPart] = [
        TrainPart("balance lower pivot", on: .balance, .round(radius: 0.105, holeRadius: 0), .steel, from: -2.05, to: -1.65),
        TrainPart("balance staff", on: .balance, .round(radius: 0.31, holeRadius: 0), .steel, from: -1.65, to: 0.65),
        TrainPart("balance upper pivot", on: .balance, .round(radius: 0.105, holeRadius: 0), .steel, from: 0.65, to: 1.05),
        TrainPart("safety roller", on: .balance, .outline(safetyRoller), .steel, from: -1.5, to: -1.3),
        // Its bottom raised from the model's −1.30 so it stays above the guard pin (top −1.22),
        // still reaching down past the fork's top (−0.97) into the notch.
        TrainPart("impulse pin", on: .balance, .outline(impulsePinOutline), .ruby, from: -1.2, to: -0.9),
        TrainPart("roller table", on: .balance, .round(radius: 1.375, holeRadius: 0), .steel, from: -0.9, to: -0.7),
        TrainPart("balance seat", on: .balance, .round(radius: 1.0, holeRadius: 0), .steel, from: -0.7, to: -0.3),
        TrainPart("balance hub", on: .balance, .round(radius: 1.25, holeRadius: 0), .brass, from: -0.3, to: 0.05),
        TrainPart("balance rim", on: .balance, .round(radius: 6.665, holeRadius: 6.05), .brass, from: -0.3, to: 0.05),
    ] + (0..<3).map { k in
        // Arms set between the impulse pin's direction and the rest, as on the model.
        TrainPart("balance arm \(k + 1)", on: .balance, .outline(arm(at: Double.pi / 3 + 2 * Double.pi * Double(k) / 3)),
                  .brass, from: -0.3, to: 0.05)
    } + [
        TrainPart("hairspring collet", on: .balance, .round(radius: 0.9, holeRadius: 0), .steel, from: 0.3, to: 0.55),
    ]
}

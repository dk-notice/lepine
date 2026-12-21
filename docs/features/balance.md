# Balance and hairspring

## What it does

The balance is the watch's timekeeper: a wheel that swings back and forth, 280° either side of
center, three times a second there and back (21,600 beats an hour, the ETA 6497-2). The
hairspring, a flat spiral, pulls it back each time. Its coils visibly close up as the balance
winds it one way and open out the other way: the spring "breathes". At each pass through
center, the impulse pin on the roller under the balance flicks the pallet fork from one banking
to the other ([escapement.md](escapement.md)).

![The balance from the dial side (no dial) mid-beat: the impulse pin (red, under the hub) in the
fork's notch, the safety roller with its crescent, the hairspring behind](../images/balance.png)

## How to use it

Run the app and look at the back. At real speed the balance's swing is visible, but each beat's
lift is over within about a frame. Time → 1/10 Speed, 1/100 Speed or 1/1000 Speed
slows everything down, the hands too ([speed.md](speed.md)). Stills work too, from the dial side with no dial, where the rollers aren't hidden
by the balance:

```
.build/release/Lepine --render a.png --time 10:08:30.1595 --view dial --dial none
.build/release/Lepine --render b.png --time 10:08:30.1625 --view dial --dial none
.build/release/Lepine --render c.png --time 10:08:30.1655 --view dial --dial none
```

In code:

```swift
let pose = Watch.pose(at: WatchTime(secondsSinceMidnight: 36_510.1625))
pose.balanceAngle                          // radians from rest, positive counterclockwise from the back
pose.angle(of: .balance)                   // Balance.restAngle + balanceAngle
Balance.forkAngle(drivenAt: 0)             // where the pin puts the fork with the balance at center
Hairspring.centerline(balanceAngle: 0)     // the spring's middle line, collet to stud
```

## How it works

**Terms.** The balance turns on its **staff**. Under the wheel, the **roller table** carries the
**impulse pin**, a ruby that hangs down into the fork's notch. Below that, the smaller **safety
roller** has a **crescent** cut in its edge. The fork's **guard pin** sits at the safety roller's
height: it passes through the crescent during the lift, and the rest of the time the roller's
edge stops the fork from leaving its banking. The hairspring's inner end is pinned to a **collet**
on the staff, its outer end to the **stud**, past the **regulator pins** (both drawn with the
frame: [frame.md](frame.md)).

**The swing** comes from `Escapement.balanceAngle(at:)`: 280° × sin(2π · 3 Hz · t), passing
center half a lift before each beat ([escapement.md](escapement.md), "Timing"). The balance's own
frame points +X at the impulse pin, so the staff's angle is `Balance.restAngle` plus the swing.

**The pin drives the fork.** During the lift (±22° of center) the fork points from its arbor at
the impulse pin's center: `Balance.forkAngle(drivenAt:)`. The pin's radius (1.262 mm) and the
balance's rest direction were fitted together so that the fork is exactly on the entry banking
at −22° and the exit banking at +22°. The fork's motion is therefore the real linkage, not a
blend, and the escape wheel follows the fork as before.

**The horns.** With the fork against a banking, the pin leaves the notch sideways. The notch's
walls run straight only as far as the pin needs them; from there each horn's inner edge flares
out along the pin's path, 0.03 mm clear of it. The edges were found by sweeping the pin's oval
round its whole swing and are written into `PalletFork.lever` as points.

**The hairspring** is an Archimedean spiral (radius growing evenly with angle) from 0.925 mm (at
the collet) to 3.52 mm, 10.8 turns at rest, then a 30° bend out to a 62° arc at 3.96 mm that ends
at the stud. With the balance swung by θ, the inner end turns by θ and the spiral's outer end
stays put, so the spiral has 10.8 − θ/360° turns spread evenly between the same two radii:
`Hairspring.centerline(balanceAngle:)`. Across the full swing the coils are 0.224 to 0.259 mm
apart. Meshes are built once, so `Hairspring.shapeAngles` lists 61 balance angles, 9.3° apart,
each with its own mesh built at start-up (`HairspringShape`, a strip swept along the centerline);
each frame draws the one nearest the balance's angle (`Hairspring.shapeIndex(for:)`). The inner
end may then be up to 4.7° off the staff's angle, which doesn't show on the round collet.

## Files

- `Sources/Movement/Balance.swift` (axis, rest angle, impulse pin, the fork driven by the pin,
  the balance's parts), `Hairspring.swift` (the 6497's numbers), `HairspringLayout.swift` (the
  spiral and its shapes), `LeverEscapement.swift` (the swing, `forkAngle(drivenAt:)`),
  `PalletFork.swift` (horns, guard pin), `Calibre.swift` (`Pose.balanceAngle`), `Arbor.swift`
- `Sources/Geometry/HairspringShape.swift`
- `Sources/LepineApp/MovementScene.swift` (draws the nearest hairspring)
- `Tests/MovementTests/BalanceTests.swift`, `Tests/GeometryTests/BalanceClearanceTests.swift`,
  `Tests/GeometryTests/FlatOutlines.swift`
- `Tests/GeometryTests/TrainClearanceTests.swift` (the balance against every arbor but the fork)

## Known limits

- The hairspring's shape steps between 61 prebuilt shapes, 9.3° of the balance apart.
- The balance's arms and rim are plain shapes; there are no timing screws or poising.
- The impulse pin is an oval, not the model's D shape; the guard pin is a flat tongue, not a pin.
- The swing doesn't shrink as the mainspring runs down (`docs/ideas.md`).
- How smooth the balance and the breathing look at real speed has no test: judged by eye.

## Decisions

- **Impulse pin at 1.262 mm, not the model's 1.04 mm,** and the balance's rest direction 2.58°
  off the line of centers: fitted so the pin carries the fork exactly between its bankings across
  ±22°. At 1.04 mm the pin would sweep the fork through 10.8°; this fork swings 13.7° (its stones
  were reset in step 5a), so the fork would have had to move on its own (step 5b).
- **The fork follows the pin** (points at its center) instead of a straight blend by the lift's
  progress, so the pin is in the notch throughout the lift (step 5b).
- **Horns shaped to the pin's exit path,** found by sweeping the pin: with the model's straight
  horns the pin would cut through them as it left the notch (step 5b).
- **Hairspring as 61 prebuilt shapes, the nearest drawn** (owner, 2026-12-04: meshes are built
  once). Each is a strip built directly, not an outline through ear clipping, which would take
  time in proportion to the square of its 2,800 points (step 5b).
- **Heights changed from the model:** the impulse pin's bottom raised from −1.30 to −1.20 so it
  stays above the guard pin; the pallet arbor's top lowered from −0.30 to −0.35 to clear the
  balance's rim (step 5b).
- **The impulse pin's radius, `Balance.restAngle`, the bankings and the horns' shape fit
  together:** changing one can leave the fork short of a banking or the pin cutting a horn
  (`BalanceTests.impulsePinCarriesTheForkFromBankingToBanking`,
  `BalanceClearanceTests.balanceNeverCutsIntoTheFork`).
- **A new part on another arbor at the hairspring's heights (z 0.3 … 0.55) must keep clear of it:**
  the hairspring isn't a `TrainPart`, so `TrainClearanceTests` doesn't see it;
  `BalanceClearanceTests.nothingReachesIntoTheHairspring` does.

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
lift is over within about a frame. View → Speed → 1/10 Speed or 1/100 Speed slows everything
down (the hands too, so they fall behind the real time); View → Speed → Real Time jumps back to
the real time. Stills work too, from the dial side with no dial, where the rollers aren't hidden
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
on the staff, its outer end to the **stud**, past the **regulator pins**.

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

**Slow motion** is in the App module (`WatchClock`): while slowed, each frame's time is the time
shown when the speed was chosen plus the real time since, times the speed. It is still worked out
from the clock rather than added up frame by frame, so it can't drift. All windows share one
clock.

## Files

- `Sources/Movement/Balance.swift` (axis, rest angle, impulse pin, the fork driven by the pin,
  the balance's parts), `Hairspring.swift` (the 6497's numbers), `HairspringLayout.swift` (the
  spiral and its shapes), `LeverEscapement.swift` (the swing, `forkAngle(drivenAt:)`),
  `PalletFork.swift` (horns, guard pin), `Calibre.swift` (`Pose.balanceAngle`), `Arbor.swift`
- `Sources/Geometry/HairspringShape.swift`
- `Sources/LepineApp/WatchClock.swift`, `LepineApp.swift` (View → Speed), `MovementView.swift`,
  `MovementScene.swift` (draws the nearest hairspring)
- `Tests/MovementTests/BalanceTests.swift`, `Tests/GeometryTests/BalanceClearanceTests.swift`,
  `Tests/GeometryTests/FlatOutlines.swift`, `Tests/AppTests/WatchClockTests.swift`

## How it was checked

- `BalanceTests`:
  - The pin puts the fork on the entry banking at −22° and the exit banking at +22°, within
    0.001°.
  - Sampled every 0.1 ms through two lifts (one each way), the pin's body lies between the notch's
    bottom and the horns' tips.
  - At each of the 61 shapes the hairspring's inner end has turned by the balance's angle and its
    outer end hasn't moved.
  - Wound tightest, the gap between neighboring coils' edges is more than 0.15 mm; most open, the spacing is more than 10%
    wider than wound tightest.
  - `shapeIndex(for:)` picks the nearest shape across the whole swing.
- `BalanceClearanceTests`:
  - Through a whole period of the balance (every 0.1 ms in the two lifts, every 0.5 ms
    elsewhere), no part of the balance cuts into a part of the fork at the same height by 0.001 mm
    or more, by their true outlines: the pin clears the notch and horns, the guard pin clears the
    safety roller.
  - At both bankings the guard pin stands between 0.03 and 0.2 mm from the safety roller.
  - Nothing on another arbor at the hairspring's heights reaches within 0.02 mm of it.
  - The balance's pieces, and the hairspring at both ends of the swing and at rest, are closed
    solids, faces outwards; the hairspring holds its length × width × height within 2%.
- `WatchClockTests`: real time is the local time; 1/100 runs 0.1 s in 10 s and changing to 1/10
  carries on from the time shown; back to real time shows the real time.
- `TrainClearanceTests.unmeshedPartsDontTouch` covers the balance against every other arbor except
  the fork.
- Stills from the back and the dial side through one beat (10:08:30.1595 to .1655) were looked
  at: the pin in the notch, the fork across, the guard pin through the crescent (one-off, step
  5b).
- Two captures of the running window differed (one-off, step 5b).

## Not checked

- View → Speed in the running app: desktop-control tools can't drive the bare executable, so the
  menu is tried by hand.
- How smooth the balance and the breathing look at real speed: judged by eye only.
- The clearance test samples one period at one time of day; every period is the same motion.

## Known limits

- No stud or regulator until step 6c: the hairspring's outer end ends in the air.
- The hairspring's shape steps between 61 prebuilt shapes, 9.3° of the balance apart.
- The balance's arms and rim are plain shapes; there are no timing screws or poising.
- The impulse pin is an oval, not the model's D shape; the guard pin is a flat tongue, not a pin.
- The swing doesn't shrink as the mainspring runs down (`docs/ideas.md`).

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
- **Slow motion is not kept between launches,** so Lepine always opens at the real time; going
  back to real time jumps to the real time rather than carrying on from the slowed time (step 5b,
  owner agreed the slow-motion choice 2026-12-05).
- **Heights changed from the model:** the impulse pin's bottom raised from −1.30 to −1.20 so it
  stays above the guard pin; the pallet arbor's top lowered from −0.30 to −0.35 to clear the
  balance's rim (step 5b).

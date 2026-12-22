# Escapement

## What it does

Lets the going train forward half an escape-wheel tooth at each beat, 6 times a second, as a
Swiss lever escapement does. The pallet fork rocks between its two bankings; its ruby stones take
turns locking the escape wheel's club teeth. Between beats the train stands still; during each
beat (8.3 ms) the wheel recoils a little, is pushed forward along the stones' impulse faces,
drops, and locks on the other stone.

![The escapement mid-beat, seen straight from the back: the exit stone (lower right) on a tooth's
impulse face](../images/escapement.png)

The balance drives the fork through its impulse pin ([balance.md](balance.md)). The Time menu
slows the app down to watch a beat.

## How to use it

Run the app and look at the back: the fork flicks at each beat, though at real speed each beat
is over within about one frame; Time → 1/100 Speed stretches it to most of a second. To
see a beat in stills, render them a millisecond or so apart, straight from the back:

```
.build/release/Lepine --render a.png --time 10:08:30.159 --view back-flat --dial none
.build/release/Lepine --render b.png --time 10:08:30.163 --view back-flat --dial none
.build/release/Lepine --render c.png --time 10:08:30.1667 --view back-flat --dial none
```

The beat ending at 10:08:30.1667 starts 8.3 ms earlier. In code:

```swift
let time = WatchTime(secondsSinceMidnight: 36_510.163)
Escapement.balanceAngle(at: time)   // radians; ±280° swing, through center before each beat
Escapement.forkAngle(at: time)      // the lever's direction, between its two bankings
Escapement.trainBeats(at: time)     // 219,060 and a fraction: the escape wheel's advance in half-teeth
Calibre.eta6497.pose(at: time).angle(of: .escape)   // every arbor's angle, from one search
```

## How it works

**Terms.** The **balance** swings back and forth; its **impulse pin** drives the fork's
**notch**, between two **horns**, while the balance is within half the **lift angle** (44°,
ETA CT 6497-2) of center. The fork's **entry stone** meets the teeth first, the **exit stone**
lets them go. A tooth resting on a stone's **locking face** is **locked**; the fork rests against
a **banking**. Unlocking, the stone slides out; on the **impulse faces** the tooth pushes the fork
on; then the tooth **drops** free and lands on the other stone. The locking faces are undercut
(**draw**), so a deeper stone lets the wheel on slightly and unlocking pushes it back slightly
(**recoil**). A **club tooth** leans the way the wheel turns, with a widened tip: **heel**
(leading corner), impulse face, **toe** (outermost point).

**Timing** (`LeverEscapement`, with the 6497's numbers in `Escapement`). The balance's angle is 280° × sin(2π · 3 Hz · t), placed so that it
passes center half a lift before each beat. A beat's motion therefore spans the 8.3 ms before the
beat and ends exactly on it: at a whole second the seconds hand points exactly at it, and
`GoingTrain.beatCount(at:)` (whole beats) is unchanged. During that lift the fork points at the
balance's impulse pin (`Balance.forkAngle(drivenAt:)`), which carries it from one banking to the
other ([balance.md](balance.md)).

**The wheel follows the stones.** The mainspring always pushes the escape wheel on, so it stands
exactly as far forward as the stones allow. `LeverEscapement.wheelAdvance(fromBeat:forkAngle:)` finds that from the shapes:
it walks the fork from its banking to its present angle in half-degree steps, and at each step
moves the wheel until a tooth meets a stone (forward in quarter-degree steps, back out of a stone
in twentieths, then halving the gap 32 times). Overlap is a polygon test (`FlatOverlap`) between
each stone and the tip of each tooth on the fork's side of the wheel. Walking from the banking
keeps track of which gap each stone is in. It starts afresh from the banking for each moment, so
nothing carries over between frames and the time shown can't drift. The result is in half-teeth
(`trainBeats`), and every arbor of the train turns from it through the gear ratios. One search
serves every part of a frame (`Calibre.pose(at:)`; `Watch.pose(at:)` forwards to the 6497's).

**After a beat.** The exit stone locks after even beats (midnight's included), the entry stone
after odd ones. The escape wheel's teeth are set on its arbor (`Escapement.wheelMounting`) so
that after beat 0 a heel rests on the exit stone's locking face.

**Shapes.** The club tooth (`ClubTooth.eta6497`) is seven points measured from the CAD model's
escape wheel: foot, heel, toe, lip, back top, back foot and the gullet's deepest point; the
gullet is one circular arc (`WheelShape`). The fork (`PalletFork`) is drawn from a few
dimensions, not traced: the lever with its notch (0.545 mm wide) and horns (their inner edges
shaped to the impulse pin's path, [balance.md](balance.md)), a guard pin under the lever's end, a hub,
and for each
stone a 0.4 mm arm ending in jaws that grip the stone's outer half. The jaws are built from the
stone's corners, so they follow it. Lever and arms are steel at z −1.22 … −0.97; the stones are
ruby (clear when ray-traced, [Ruby jewels](ruby.md)) at z −1.55 … −1.05, reaching down past the escape wheel
(−1.35 … −1.25).

## Files

- `Sources/Movement/LeverEscapement.swift` (timing, the fork driven by the impulse pin, the
  wheel against the stones, for any calibre), `Escapement.swift` (the 6497's swing, lift angle
  and locked toe angle), `PalletFork.swift` (pivot, bankings, stones, fork shapes),
  `Balance.swift`, `ClubTooth.swift`, `FlatOverlap.swift`, `Calibre.swift` (`Calibre.pose(at:)`)
- `Sources/Geometry/WheelShape.swift` (club-tooth outline), `TrainPartShape.swift` (flat
  outlines)
- `Sources/LepineApp/OrbitCamera.swift` (the `back-flat` preset), `RenderCommand.swift`
  (`--view back-flat`)
- `Tests/MovementTests/EscapementTests.swift`, `Tests/GeometryTests/EscapementClearanceTests.swift`,
  `Tests/GeometryTests/FlatOutlines.swift`
- `Tests/GeometryTests/WheelShapeTests.swift` (the escape wheel's mesh)

## Known limits

- The lock is deep: the fork travels 3.4° (exit) and 4.2° (entry) before the wheel moves on,
  against about 2° in a well-adjusted watch. The total swing is 13.7°.
- Landing after the drop, the wheel runs up to 0.2° past the entry stone's lock and is pushed
  back: the entry stone isn't yet deep enough when the exit stone lets go.
- The stones are set differently from the CAD model (see Decisions).
- The fork follows the impulse pin through the whole lift; in a real watch the escape wheel
  pushes the fork ahead of the pin during impulse, and the pin and notch have play.
- The clearance test judges by corners: two edges crossing with no corner inside the other outline
  would be missed. The outlines' points are close enough that this isn't expected.
- How smooth a beat looks at real speed (about one frame at 120 Hz) is judged by eye, and the
  search's cost a frame has no test: View → Show Statistics shows the frame rate.

## Decisions

- **The wheel's position is found from the shapes, not drawn as a curve,** so the teeth can't
  pass through the stones whatever their shapes. Still a function of the time alone, so scripted
  in the owner's sense (owner, 2026-12-04: scripted, not simulated) (step 5a).
- **Stones reset from the CAD model's positions.** As modeled, the entry stone's locking face met
  a tooth after 9.8° of the wheel's turn instead of 12°, so the drop never landed on a locking
  face, and no small change of the bankings alone fixed it. The entry stone is moved 3.37° round the
  escape axis (0.2 mm) and 0.006 mm along its length, the exit stone 0.93°, and the exit stone drawn 0.063 mm out of its arm,
  as a watchmaker sets stones in their slots. Then the steps are equal and lock-to-lock is half a
  tooth. The settings came from a throwaway simulation that tracked the wheel through both swings
  and searched for equal steps, a lock of about 2° and no bounce (step 5a).
- **Bankings at 42.37° and 56.08°** (the lever's direction), fitted with the stones; the entry
  banking was then trimmed 0.08° so the wheel arrives within 0.001° of exactly half a tooth on
  (tested; 0.0001° in the fit) (step 5a).
- **Each beat's motion ends on the beat,** not centered on it, so whole seconds stay exact and
  `beatCount(at:)` keeps its meaning (step 5a).
- **The fork body is raised 0.08 mm** above the model's height to clear the escape wheel, which
  the model's fork cut into by 0.05 mm; the stones keep the model's heights (step 5a).
- **One escapement search per frame** (`Calibre.pose(at:)`): asking every part separately ran the
  search about 30 times a frame (step 5a).
- **The wheel's lock depends on the stones' corners, the bankings, `ClubTooth.eta6497`,
  `Escapement.lockedToeAngle` and the escape arbor's phase:** changing any of them can make the
  wheel rest off a locking face or cut a stone
  (`EscapementTests.wheelRestsOnALockingFaceAtEachBanking`, `EscapementClearanceTests`).

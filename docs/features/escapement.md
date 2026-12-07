# Escapement

## What it does

Lets the going train forward half an escape-wheel tooth at each beat, 6 times a second, as a
Swiss lever escapement does. The pallet fork rocks between its two bankings; its ruby stones take
turns locking the escape wheel's club teeth. Between beats the train stands still; during each
beat (8.3 ms) the wheel recoils a little, is pushed forward along the stones' impulse faces,
drops, and locks on the other stone.

![The escapement mid-beat, seen straight from the back: the exit stone (lower right) on a tooth's
impulse face](../images/escapement.png)

The balance drives the fork through its impulse pin ([balance.md](balance.md)). View → Speed
slows the app down to watch a beat.

## How to use it

Run the app and look at the back: the fork flicks at each beat, though at real speed each beat
is over within about one frame; View → Speed → 1/100 Speed stretches it to most of a second. To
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

## How it was checked

- `EscapementTests`:
  - The balance passes center 6 times a second, swinging 280° either side.
  - Sampled every 0.1 ms over a second: outside ±22° the train is at a whole beat and the fork
    on a banking; inside, both move.
  - Each beat ends exactly a whole number of beats on (10:08:30 and the next 11 beats), with no
    jump into or out of the lift (within 1/12,000 of a beat).
  - At each banking the wheel rests within 0.001° of a locking face, in both directions.
  - The fork rests on the exit banking after even beats and the entry banking after odd ones,
    and is within 0.2° of halfway across mid-lift.
  - Recoil is between 0.1° and 1°; landing, the wheel overshoots the next lock by less than 0.3°.
- `EscapementClearanceTests`:
  - At 604 moments through two beats (one each way) and at rest, no fork part cuts into an
    escape-arbor part at the same height by 0.001 mm or more, judged by their true outlines.
  - At rest the locking stone reaches more than 0.05 mm inside the teeth's tips and touches a
    tooth (within 0.001 mm); the other stone stands clear.
  - The fork's pieces are closed solids, faces outwards.
- `WheelShapeTests` builds the escape wheel with the other gears (closed, volume, 15 tips, outline
  from gullet bottom to toe).
- The stone positions and bankings were found with a throwaway simulation that tracked the wheel
  against the stones through both swings and searched the stones' settings for equal half-tooth
  steps, a lock of about 2° and no bounce (one-off, step 5a).
- Stills straight from the back at 8 moments through one beat were looked at: the exit stone
  unlocks, its impulse face carries the tooth, the next tooth lands on the entry stone (one-off,
  step 5a).
- Two captures of the running window 1.2 s apart differed (one-off, step 5a).
- In release builds, rendering a frame mid-lift took no longer than one at rest (60–70 ms each,
  nearly all start-up) (one-off, step 5a).

## Not checked

- Penetration is judged by corners: a corner of one outline inside the other. Two edges crossing
  with no corner inside would be missed; the outlines' points are close enough that this isn't
  expected.
- The clearance test samples two beats at one time of day. Other beats differ only by which
  teeth are used, and all teeth are alike.
- How smooth a beat looks at real speed: about one frame at 120 Hz, judged by eye only.
- Frame time with the search running has no test; View → Show Statistics shows it.

## Known limits

- The lock is deep: the fork travels 3.4° (exit) and 4.2° (entry) before the wheel moves on,
  against about 2° in a well-adjusted watch. The total swing is 13.7°.
- Landing after the drop, the wheel runs up to 0.2° past the entry stone's lock and is pushed
  back: the entry stone isn't yet deep enough when the exit stone lets go.
- The stones are set differently from the CAD model (see Decisions).
- The fork follows the impulse pin through the whole lift; in a real watch the escape wheel
  pushes the fork ahead of the pin during impulse, and the pin and notch have play.

## Decisions

- **The wheel's position is found from the shapes, not drawn as a curve,** so the teeth can't
  pass through the stones whatever their shapes. Still a function of the time alone, so scripted
  in the owner's sense (owner, 2026-12-04: scripted, not simulated) (step 5a).
- **Stones reset from the CAD model's positions.** As modeled, the entry stone's locking face met
  a tooth after 9.8° of the wheel's turn instead of 12°, so the drop never landed on a locking
  face, and no small change of the bankings alone fixed it. The entry stone is moved 3.37° round the
  escape axis (0.2 mm) and 0.006 mm along its length, the exit stone 0.93°, and the exit stone drawn 0.063 mm out of its arm,
  as a watchmaker sets stones in their slots. Then the steps are equal and lock-to-lock is half a
  tooth (step 5a).
- **Bankings at 42.37° and 56.08°** (the lever's direction), fitted with the stones; the entry
  banking was then trimmed 0.08° so the wheel arrives within 0.001° of exactly half a tooth on
  (tested; 0.0001° in the fit) (step 5a).
- **Each beat's motion ends on the beat,** not centered on it, so whole seconds stay exact and
  `beatCount(at:)` keeps its meaning (step 5a).
- **The fork body is raised 0.08 mm** above the model's height to clear the escape wheel, which
  the model's fork cut into by 0.05 mm; the stones keep the model's heights (step 5a).
- **One escapement search per frame** (`Calibre.pose(at:)`): asking every part separately ran the
  search about 30 times a frame (step 5a).

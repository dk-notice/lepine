# Going train

## What it does

Places the going train of an ETA 6497-2 (the barrel, center, third, fourth and escape wheels,
their pinions and arbors) where the real movement has them, and turns every arbor at its true
rate from the time of day. The train stands still between beats and moves forward 6 times a
second, as a real one does, turning the fourth wheel (small seconds) 1° a beat; the center wheel
(minutes) turns once an hour. Each step takes the 8.3 ms before the beat, as the escapement lets
the escape wheel go ([Escapement](escapement.md)).

![The going train at 10:08:30, seen from the back](../images/going-train.png)

## How to use it

```swift
import Movement

let time = WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30)
GoingTrain.angle(of: .fourth, at: time)     // radians, counterclockwise seen from the back
GoingTrain.beatCount(at: time)              // 219,060 whole beats since midnight
GoingTrain.arbors                           // the geared arbors: all but the pallet fork and balance
GoingTrain.beatsPerTurn(of: .center)        // 21,600: once an hour
GoingTrain.angle(of: .escape, beats: 10.5)  // any beat count, fractions too (during a beat)
GoingTrain.axis(of: .third)                 // [-2.6623, -6.0741] mm
for part in GoingTrain.parts { … }          // every wheel, pinion and arbor, with its heights
```

`TrainPartShape.mesh(for:)` (Geometry) builds any part's mesh; the app draws each one where
the calibre's frame tree puts it, turned by its arbor's angle plus its mounting angle
(`Calibre.transform(of:in:)`).

## How it works

**Tooth counts.** From the 6497 in ETA's training tool, as listed by
[horology-student.org](http://horology-student.org/movements/modern-eta-and-clones/unitas-eta-6497-6498/):

| Arbor | Wheel | Pinion | Beats per turn |
|---|---|---|---|
| Barrel | 90 | | 108,000 (5 hours) |
| Center | 80 | 18 | 21,600 (1 hour) |
| Third | 60 | 10 | 2,700 (7.5 minutes) |
| Fourth | 120 | 8 | 360 (1 minute) |
| Escape | 15 | 10 | 30 (5 seconds) |

The barrel's 90 teeth and the center pinion's 18 leaves are the GrabCAD model's: no published
count was found. The ratios give 80/10 × 60/8 = 60 turns of the fourth wheel per turn of the
center wheel, and 120/10 = 12 escape-wheel turns a minute: 12 × 15 teeth × 2 beats a tooth =
360 beats a minute, 21,600 an hour. That is the 6497-2's rate; the 6497-1 beats 18,000.

**Motion.** `beatCount(at:)` is the whole number of beats since midnight on the dial (seconds × 6,
rounded down). `angle(of:at:)` uses `Escapement.trainBeats(at:)`, the same number while the
train is locked and a fraction more during a beat. The escape wheel moves half a tooth per beat, so it turns once every 30 beats;
each mesh up the train multiplies that by the driver's teeth over the driven gear's leaves
(`beatsPerTurn(of:)`). These rules are `GearTrain`'s, the same for any calibre; `GoingTrain`
holds the 6497's numbers and reaches them. The same rule carries on through the motion works ([Motion works and hands](motion-works-and-hands.md)). Every count is a whole number, so an arbor's angle is
2π × (beats mod beats-per-turn) / beats-per-turn: exact at any time of day, with nothing summed
frame by frame. The direction reverses at each mesh. The center and fourth wheels turn
counterclockwise seen from the back, so their hands turn clockwise on the dial.

**Teeth interlock.** Each arbor has a starting angle (`phase(of:)`) chosen so that when a driver
tooth points straight at the driven axis, the driven gear has the middle of a gap pointing
straight back. The center arbor starts at 0 and the others follow mesh by mesh. From there the
gears roll together, since their angles keep the gear ratio exactly.

**Layout.** Each arbor's axis, each part's height and the wheels' rims, spokes and hubs were
measured from Steen Winther's GrabCAD model of the 6497-1 (`ASSETS.md`) with
`scripts/measure-cad.py`. The model's VRML export holds each part as its own mesh in its
assembled position (the escape wheel, pinion and arbor are one mesh, split by height); the
script finds each one's axis, flat faces, tooth count and the circles of its outline. The
escape arbor's length was read from that mesh's height by hand, and the barrel drum runs up to
the teeth (z −0.05); the model's drum wall has no points between z −0.3 and the teeth. A meshing pair shares one module, set so its two pitch radii add up to the
measured distance between the axes: barrel and center pinion 0.1765, center wheel and third
pinion 0.1474, third wheel and fourth pinion 0.1457, fourth wheel and escape pinion 0.0725.

**Frame.** Lepine's x and y are the model's x and z; Lepine's z is the model's −y, so +Z points
from the dial towards the back (`CLAUDE.md`, "Units"). The center wheel's axis is the origin.

**Shapes.** Wheels have ogival teeth with spokes; pinions have narrow leaves with rounded tips
and are solid; the escape wheel has measured club teeth ([Escapement](escapement.md)); the barrel's toothed end is a disc without spokes, its arbor hole filled by the
barrel arbor. All are built by `WheelShape`
([Wheel geometry](wheel-geometry.md)). Arbors and the barrel drum are plain extruded circles,
each of one radius. The center arbor is two of them: radius 0.6 mm from z −1.41 up (the model's
is 0.75 for a short way), and radius 0.375 mm below that, inside the cannon pinion; and the drum has no lip (the
model's is 7.8 mm at its far end).
Each part records its metal (`TrainPart.Metal`): wheels and barrel brass, pinions and arbors
steel. The app draws brass parts gilt and steel ones polished steel
([Materials and lighting](materials-and-lighting.md)).

## Files

- `Sources/Movement/GoingTrain.swift` (the 6497's counts and layout), `GearTrain.swift` (ratios,
  directions, phases and angles, for any calibre), `TrainPart.swift`, `Arbor.swift`,
  `WheelSpec.swift`
- `Sources/Geometry/TrainPartShape.swift`, `WheelShape.swift`, `Outline.swift`
  (`Outline.circle(radius:maxStep:)`)
- `Sources/LepineApp/MovementScene.swift` (draws the parts)
- `scripts/measure-cad.py` (needs the GrabCAD model in `reference/grabcad/`)
- `Tests/MovementTests/GoingTrainTests.swift`, `Tests/GeometryTests/TrainClearanceTests.swift`,
  `Tests/GeometryTests/WheelShapeTests.swift`

## How it was checked

- `GoingTrainTests`:
  - The center wheel turns once an hour and the fourth wheel once a minute (by beats per turn,
    and by angle at :00, :15/:30 and the next minute or hour).
  - 6 beats a second; the escape wheel takes 30 beats a turn (half a tooth a beat); the fourth
    wheel steps exactly 1° a beat.
  - Nothing moves within a beat, and every arbor moves at the next one.
  - Directions alternate at each mesh, with the center and fourth wheels counterclockwise seen
    from the back.
  - Meshing axes sit the sum of their pitch radii apart, within 0.005 mm.
  - Angles at 10:08:30 are right.
  - Every arbor but the barrel turns a whole number of times a day.
  - Each toothed part's spec is as thick as its place on the arbor.
- `TrainClearanceTests`:
  - Across one tooth's worth of turning (60 positions, including fractions of a beat), no gear's
    teeth enter the outline of the gear it meshes with by 0.001 mm or more.
  - Meshing teeth reach into each other's gaps.
  - Parts on different arbors at overlapping heights are more than 0.02 mm apart, unless they
    mesh or are the pallet fork and the escape arbor (`EscapementClearanceTests` checks those) or
    the pallet fork and the balance (`BalanceClearanceTests`).
- `WheelShapeTests` builds every wheel and pinion of the train (closed mesh, volume, tooth count,
  pitch circle for all but the escape wheel).
- Turning each driven gear half a tooth out of place, then a quarter of a tooth, made all four
  meshes fail the overlap test (one-off, step 3).
- Stills at 10:08:30, 10:08:30.1, 10:08:30.2 and 10:08:45 were rendered and compared. The first
  two were byte-identical (same beat), and 30.2 differed (next beat). At :45 the fourth wheel had
  turned a quarter, the third wheel a few degrees, and the escape wheel was back where it started
  (3 whole turns) (one-off, step 3).
- Two window screenshots 1.5 s apart differed; with Metal API validation on, the app printed
  nothing but the validation banner (one-off, step 3).

## Not checked

- Tooth counts are from one secondary source. ETA's CT 6497-2 (`ASSETS.md`) confirms the
  21,600 A/h rate they give, but lists no tooth counts.
- The overlap test treats each gear as a flat outline. It doesn't check that real watch tooth
  profiles roll smoothly, only that these ones never cut into each other. It tests each
  outline's corner points against the other outline (fine enough with 2° steps, not exact
  between corners), relies on each outline crossing every ray from its axis once, and samples one
  driver tooth from beat 1,000.
- `unmeshedPartsDontTouch` compares outer radii, a circle round each part. The tightest real
  clearances are the third wheel to the fourth arbor (0.125 mm) and the drum to the third wheel
  (0.133 mm).

## Known limits

- Changing a tooth count so that an arbor's beats per turn isn't a whole number stops the program
  (`GearTrain.init`, when the train is built).
- The barrel turns once in 5 hours, which doesn't divide a day, so it jumps by a fifth of a turn
  at midnight. Every other arbor turns a whole number of times a day.
- The barrel arbor isn't a separate part in the model; its size is a guess. It turns with the
  drum and ends at z 1.2, where the ratchet wheel (standing still, [frame.md](frame.md)) sits.
- Window corners and tooth roots are sharp ([Wheel geometry](wheel-geometry.md)).

## Decisions

- **The 6497-2, at 21,600 beats an hour.** The GrabCAD model's counts can't keep time (84 teeth
  on the center, third and fourth wheels and 12 leaves on the third and fourth pinions give
  49:1, not 60:1). The only full published counts
  give 21,600 an hour, the -2's rate, so the -2 is modeled instead of the -1 (owner, 2026-12-04;
  step 3).
- **Positions from the model, counts from the published list,** with each pair's module derived
  from the measured axis distance. Only the barrel and center pinion keep the model's counts
  (step 3).
- **Measured from the VRML export, not the STEP file.** The STEP file is one body of 85 unnamed
  solids in local coordinates; the VRML export has each part placed. Only numbers are copied, with
  the script kept so they can be re-checked (step 3).
- **Barrel drum 7.35 mm in radius, not the model's 7.6.** The published 60-tooth third wheel is
  larger than the model's 84-tooth one and would touch the drum; 7.35 leaves about 0.13 mm (step 3).
- **Angles from the beat count modulo each arbor's beats per turn,** not seconds × a rate, so they
  stay exact over a day and the train steps rather than sweeps (step 3). The count is fractional
  only during each beat's 8.3 ms lift (step 5a).

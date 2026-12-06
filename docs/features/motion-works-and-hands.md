# Motion works and hands

## What it does

Puts the motion works under the main plate (the cannon pinion, minute wheel and hour wheel) and
three Breguet hands on the dial side: hour, minute and small seconds. They show local time. The
hands are driven through the gear train like every other part, so they step 6 times a second
with it: the seconds hand by 1°, the minute and hour hands by tiny amounts.

![The hands at 10:08:30, seen from the dial side with the dial off](../images/hands-dial.png)

12 o'clock points towards the crown (+Y) and the small seconds sit at 6, round the fourth arbor:
the open-face pocket-watch layout. The dial sits between the motion works and the hands
([Dial](dial.md)).

## How to use it

```
.build/release/Lepine --render dial.png --view dial --time 10:08:30 --dial none
```

In the window, drag the watch round to the dial side ([App window](app-and-render.md)).

```swift
import Movement

let time = WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30)
Hand.minute.angle(at: time)          // radians clockwise from 12, seen from the dial: 8.5/60 of a turn
Hand.hour.arbor                      // .hourWheel
GoingTrain.beatsPerTurn(of: .hourWheel)  // 259,200: once in 12 hours
for part in Watch.parts { … }        // going train, motion works and hands
```

## How it works

**Motion works.** The cannon pinion sits on the center arbor, so it turns with the minute hand,
once an hour. Its 12 leaves drive the 36-tooth minute wheel, which turns on a stud fixed to the
plate. The minute wheel's 10-leaf pinion drives the 40-tooth hour wheel, which turns loose round
the cannon pinion: 36/12 × 40/10 = 12 turns of the minute hand per turn of the hour hand. Every
count, position and height was measured from the GrabCAD model with `scripts/measure-cad.py`
(its motion-works section, the last lines it prints). The counts agree with a diagram of the
6497 motion works posted on [Watch Repair Talk](https://www.watchrepairtalk.com/topic/29282-diagram-for-6497-motion-works/) (April 2024), which gives 12/36/10/40
and 12:1. ETA's documents and horology-student.org give none. As in the going train, each meshing pair shares one module, set so
the pitch radii add up to the measured axis distance (5.1956 mm for both pairs): 0.21648 and
0.20782.

| Part | Teeth | On | Height (z, mm) |
|---|---|---|---|
| Cannon pinion | 12 | Center arbor | −1.9 … −1.41, pipe on to −3.93 |
| Minute wheel | 36 | Minute wheel stud, (4.6096, 2.3970) | −1.85 … −1.4 |
| Minute pinion | 10 | Minute wheel stud | −2.3 … −1.85 |
| Hour wheel | 40 | Center axis, loose | −2.2 … −1.9, pipe on to −3.55 |

**Arbor motion.** The motion works are two more arbors (`Arbor.minuteWheel`, `.hourWheel`) and
two more meshings (`MotionWorks.meshings`). `GearTrain` works out every arbor's beats per turn
and starting angle (phase) the same way for both: from the escape wheel (30 beats a turn) and
the center arbor (phase 0), across each mesh in whichever direction it is reached. So the hour
wheel turns once every 259,200 beats, exact over any time.

**Hands.** Each hand is a part (`TrainPart`) on its arbor: the minute hand on the center arbor
(it rides on the cannon pinion's pipe), the hour hand on the hour wheel, the seconds hand on the
fourth arbor. A hand's outline points along +X; it is mounted a quarter turn on, plus the
dial's angle (0 for the 6497: `Calibre.dialAngle`), less the arbor's phase
(`TrainPart.mountingAngle`, `Hand.part(in:dialAngle:)`), so it points at 12 when its arbor is at the top of
its turn. `Hand.angle(at:)` gives where it points, clockwise from 12 seen from the dial.

**Shapes.** `HandShape` traces each hand's outline as one loop: round the hub (and tail), along
the slim shaft, round the outside of the ring, along the spear to the tip, then the same
mirrored. The ring's inside and the hour hand's hole (over the cannon pinion's pipe) are holes.
The hour and minute hands are Breguet hands (a ring near the tip); the seconds hand is a needle
with a short tail.

| Hand | Length | Ring center, outer/inner radius | Height (z, mm) |
|---|---|---|---|
| Hour | 11 | 8, 1.25 / 0.8 | −3.57 … −3.47 |
| Minute | 16 | 12.4, 0.95 / 0.6 | −3.98 … −3.88 |
| Seconds | 3.6 (tail 1) | none | −3.05 … −2.97 |

Hands are drawn as a glossy blue metal (`TrainPart.Metal.bluedSteel`, linear RGB 0.18, 0.38,
0.95), lighter than real blued steel so they read against the dark background; its color that
shifts with angle comes in step 7c-2 ([Materials and lighting](materials-and-lighting.md)).

## Files

- `Sources/Movement/MotionWorks.swift`, `Hand.swift`, `HandSpec.swift`, `Arbor.swift`; arbor
  motion in `GearTrain.swift`; the parts and meshings put together in `ETA6497.swift`
- `Sources/Geometry/HandShape.swift`, `TrainPartShape.swift`
- `scripts/measure-cad.py` (motion-works section)
- `Tests/MovementTests/HandTests.swift`, `Tests/MovementTests/MotionWorksTests.swift`,
  `Tests/GeometryTests/HandShapeTests.swift`; the motion works are also in `GoingTrainTests`,
  `TrainClearanceTests` and `WheelShapeTests`, which go through `Watch.parts` and
  `Watch.meshings` (the 6497's: `Calibre.eta6497`)

## How it was checked

- `HandTests`:
  - All hands point at 12 at midnight and noon.
  - Hands at 10:08:30, 3:00 and 18:45 are right.
  - Reading one moment in UTC and in Asia/Kolkata (5½ hours apart) moves the hour hand 5½
    hours and the minute hand half a turn, and leaves the seconds hand alone.
  - The minute hand sits more than 0.2 mm further out from the plate than the hour hand (0.31
    mm), so they pass without touching.
  - Each hand is mounted to point at 12.
- `MotionWorksTests`:
  - The hour wheel turns once in 12 hours, the minute wheel once in 3 hours, the other way.
  - The hour wheel shares the center axis.
- `GoingTrainTests` covers the new arbors and meshings too: directions alternate (the three hand
  arbors turn clockwise from the dial), meshing axes sit the sum of their pitch radii apart,
  every arbor but the barrel turns a whole number of times a day, and hands and gears are as
  thick as their place.
- `TrainClearanceTests`: motion-works teeth don't overlap while turning and do engage. Parts on
  one axis but different arbors (the hour wheel round the cannon pinion, the hour hand round its
  pipe) fit inside each other's holes with more than 0.02 mm to spare.
- `HandShapeTests`: each hand's mesh is closed, has no bad values or slivers, and holds its
  outline's area × thickness. Its tip is at its length on +X, its outline is mirror-symmetric,
  and the ring and hub holes are there.
- Turning the minute wheel half a tooth out of place made the cannon pinion–minute wheel overlap
  test fail; turning the hour wheel a quarter of a tooth made the minute pinion–hour wheel one
  fail (one-off, step 4a).
- Dial-side renders at 10:08:30, 12:00:00, 03:00:00 and 18:45:15 were looked at: each showed the
  right time, with the seconds hand in its subdial at 6 (one-off, step 4a).

## Not checked

- The motion-works counts rest on the CAD model and one forum diagram, not on an ETA document.
- Hand sizes and shapes are chosen, not measured: the model has no hands.
- The clearance test treats a hand as a circle of its full length. The dial keeps out of the
  hands' heights (`DialShapeTests`).

## Known limits

- The minute wheel's windows are straight spokes (1.6 mm wide, chosen); the model's are rounded.
- The minute wheel has no stud drawn, and its hub is solid.
- The pipes have one radius each, where the model's step a little along their length; the hour
  wheel's hole and its pipe's bore (both 1.5 mm across) are chosen to clear the cannon pinion's
  pipe (1.13 mm across).
- The hour hand's hole (radius 0.6) clears the cannon pinion's pipe (radius 0.565) by only
  0.035 mm, just over the 0.02 mm `TrainClearanceTests.unmeshedPartsDontTouch` requires: widening
  the pipe or shrinking the hole fails it.
- The minute and seconds hands have solid hubs: they sit over the ends of their pipe and arbor
  rather than fitting onto them.
- A new part or meshing must be in its calibre's parts or meshings (for the 6497,
  `GoingTrain`'s or `MotionWorks`' lists, put together in `ETA6497.swift`) to be drawn and
  covered by the tests.
- The hands can't be set: there is no crown or friction slip yet. They always show the clock.
- The hands are a light, glossy blue metal, not blued steel with its color that shifts with angle (step 7c-2).

## Decisions

- **12 at the crown, small seconds at 6:** the open-face pocket-watch layout. The model's
  winding stem (+Y) and fourth wheel (−Y) already sit that way. Most 6497s in wristwatches are
  shown crown at 3, seconds at 9; both put the seconds opposite the crown, so both are Lépine,
  and crown at 12 suits a pocket watch (owner, 2026-12-04, reconfirmed; step 4a).
- **Breguet hands** for the hour and minute; a plain needle for the seconds (owner, 2026-12-04;
  step 4a).
- **Motion-works counts from the CAD model** (12/36, 10/40), confirmed by the Watch Repair Talk
  diagram; ETA publishes none (step 4a).
- **Motion works as arbors and meshings like the going train's,** with beats per turn and phase
  propagated across every mesh. One mechanism drives every part from the beat count, and the
  mesh and clearance tests cover the motion works for free (step 4a).
- **A hand is a part on its arbor with a mounting angle,** not a separately posed object, so the
  app draws every part with one rule: arbor angle + mounting angle (step 4a).
- **Hands a light blue until step 7c-2:** first drawn near black, they vanished against the
  dark background wherever they reached past the gears (owner, 2026-12-04; step 4a). Since
  step 7a a glossy blue metal of the same color.
- **Hand outlines traced as one loop,** because `Outline` has no union of shapes (step 4a).

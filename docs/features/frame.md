# Frame: plates and bridges

## What it does

The fixed parts every moving part is mounted in: the **main plate** (the round base), and on
its back the **barrel bridge**, the **train-wheel bridge**, the **balance cock** and, under the
balance, the **pallet bridge**. From the back they cover most of the going train, as on a real
6497; the escapement, the balance and the wheels' edges show through the gaps, the holes and the
barrel bridge's window. From the dial side the plate sits behind the motion works.

Plain gray for now, the plate darker than the bridges so their edges show: real materials come
in step 7. Jewels, screws and the winding wheels come in step 6b; until then each arbor's end
shows in an empty hole, and the ratchet and crown wheels' recesses in the barrel bridge are
empty.

## How to use it

View → Frame shows or hides the plates and bridges in every window (on by default, kept between
launches). With it off, the back shows the bare train as before. For still images:

```
.build/release/Lepine --render back.png --frame off     # without the plates and bridges
```

`--frame` takes `on` (the default) or `off`, whatever the window's setting.

## How it works

**Slabs.** Each part is a stack of **slabs** (`FramePart`): a flat region between two heights.
A plate's **sinks** (pockets the wheels turn in) and a bridge's **reliefs** (its underside cut
away where a wheel passes) and **recesses** (its top cut down for the ratchet and crown wheels)
are where one slab's region is smaller than the next. For example, the main plate has slabs
between z −2.25, −1.75, −1.65, −1.35, −1.0, −0.67, −0.5 and 0; the barrel's deep sink
(radius 8.17 mm round its axis, floor −1.65) is cut out of every slab from −1.65 up.

**Regions.** A region (`FlatRegion`) is circles and polygons joined, overlapped and cut, so a
bridge is a few measured corners and radii, not a traced outline. It answers "is this point
inside" exactly through a signed distance, which the tests use directly.

**Meshes.** Geometry traces each slab's region into outlines by marching squares on a 0.02 mm
grid (`RegionContour`): the boundary is placed by interpolating the signed distance along each
grid cell's edges, then thinned to within 0.002 mm and sorted into outer boundaries and holes.
Blocks of 16 × 16 cells far from the boundary are skipped. Each outline is extruded between the
slab's heights (`Extrusion`), and a part's slabs are joined into one mesh, built once at start-up
and drawn unmoved.

**What sits where.** The plate: Ø 36.60 mm, z −2.25 to 0. The bridges stand on its back face
(z 0) and reach 1.95 mm (the train-wheel bridge 1.96); the balance cock reaches 1.25 and stands
on the plate only away from the balance, its arm 0.75 above the plate over the balance and
hairspring. The pallet bridge sits in the plate's balance pocket, z −1.0 to −0.4, its underside
cut away over the fork's lever. Every arbor that turns in jewels passes through a hole in the
plate below and a bridge above (the minute wheel turns on a stud, the hour wheel round the
cannon pinion).

## Files

- `Sources/Movement/FlatRegion.swift`: regions and their signed distance.
- `Sources/Movement/FramePart.swift`: a part as slabs.
- `Sources/Movement/MainPlate.swift`: the plate's holes, sinks and recesses.
- `Sources/Movement/Bridges.swift`: the four bridges' outlines, holes, reliefs and recesses.
- `Sources/Movement/Frame.swift`: the list of frame parts and their height range.
- `Sources/Geometry/RegionContour.swift`: marching squares, thinning, holes.
- `Sources/Geometry/FramePartShape.swift`: slabs to meshes.
- `Sources/LepineApp/MovementScene.swift` (drawing, colors), `LepineApp.swift` (View → Frame),
  `MovementView.swift` (passes the setting to each window), `RenderCommand.swift` (`--frame`).
- `Tests/GeometryTests/FrameClearanceTests.swift`; `FlatOutlines.swift` (`filled`, points
  covering a flat shape); `Tests/AppTests/ReferenceImageTests.swift` with
  `References/back-ring-no-frame.png`; `Tests/AppTests/RenderCommandTests.swift`.

## How it was checked

- `FrameClearanceTests.turningPartsClearTheFrame`: every turning part, as the disc it sweeps
  (the balance included), and the hairspring keep 0.01 mm clear of every slab at their heights.
- `FrameClearanceTests.palletForkClearsTheFrameAcrossItsSwing`: the fork's pieces by their true
  outlines, from 1° beyond one banking to 1° beyond the other, keep 0.01 mm clear.
- `FrameClearanceTests.everyArborIsHeldBelowAndAbove`: each arbor turning in jewels has a slab
  below and one above with a hole at its axis and material on a 2 mm circle round it.
- `FrameClearanceTests.frameMatchesETAsSize`: Ø 36.60 mm, nothing reaching past the plate, and
  a height within 0.3 mm of ETA's 4.50 without exceeding it.
- `FrameClearanceTests.framePartIsAClosedSolidThatFollowsItsShape`: every slab of every part is
  closed and faces outwards, and every outline point lies within 0.01 mm of its region's edge.
- `ReferenceImageTests`: `back-ring`, `dial-ring` and `dial-none` show the frame;
  `back-ring-no-frame` is the image stored before the frame existed, so frame-off draws
  exactly the old scene. `RenderCommandTests.frameIsShownUnlessTurnedOff`.
- Back, flat-back and dial-side renders at 10:08:30 looked at beside the CAD model's renders.
- The third wheel's sink shrunk from 4.75 to 4.4 mm: `turningPartsClearTheFrame` failed,
  naming the third wheel and the plate's slabs (one-off, step 6a).

## Not checked

- Frame parts against each other (a bridge against the plate): they touch at faces by design,
  and nothing checks they don't overlap elsewhere.
- How closely the drawn outlines follow the CAD model's: compared by eye only.
- View → Frame in the window: tried by hand.

## Known limits

- Sinks and recesses are circles and slots round the arbors; the model's are irregular and in
  places at several depths (each is drawn at its deepest). Hidden under the bridges except
  round the balance.
- Not drawn yet: the keyless works' recesses on the dial side, the winding stem's slot, the
  click's recess, steady pins, screw holes and the plate's edge lip.
- Corners where two shapes meet are rounded by about one grid step (0.02 mm).
- Start-up builds the frame's meshes each launch (the whole app's render with `--render` takes
  about 1 s).

## Decisions

- **Drawn from a few measured dimensions, not traced** from the CAD model (`ASSETS.md`: nothing
  derived from its meshes is committed); measured on height maps of the model sampled every
  0.1 mm (step 6a, owner 2026-12-05).
- **Slabs of flat regions, traced by marching squares**, rather than polygon booleans: circles
  and polygons combine exactly through signed distances, and the tracing needs no special
  cases (step 6a).
- **Sizes fitted to this model's parts where they differ from the CAD model's**: the escape
  sink 3.4 mm (club teeth reach 3.25), the hour-wheel recess 4.5 mm (wheel 4.36), the barrel
  bridge's bearing 1.22 mm (arbor 1.2), the fork pocket shaped to this fork (step 6a).
- **Diameter from ETA (36.60 mm)**, not the model's 36.4 / 37.2 mm; height as the model's
  (4.21 mm from plate to bridges), checked within 0.3 mm of ETA's 4.50 (step 6a).
- **View → Frame, on by default**, because the bridges hide most of the train from the back
  (owner, 2026-12-05).

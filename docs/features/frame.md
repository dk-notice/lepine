# Frame: plates, bridges, jewels, screws, winding works and regulator

## What it does

The fixed parts every moving part is mounted in: the **main plate** (the round base), and on
its back the **barrel bridge**, the **train-wheel bridge**, the **balance cock** and, under the
balance, the **pallet bridge**. From the back they cover most of the going train, as on a real
6497; the escapement, the balance and the wheels' edges show through the gaps, the holes and the
barrel bridge's window. From the dial side the plate sits behind the motion works.

Set in them: the **jewels** each arbor turns in (14 rubies, which with the impulse pin and the
two pallet stones make ETA's 17), the balance's two **shock settings** with their cap jewels and
lyre springs, and the eight **screws** that hold the bridges down, each head in a **screw sink**.

On the barrel bridge, the **winding works**: the **ratchet wheel** over the barrel and the
**crown wheel** meshing with it, each held by a screw, and the **click** with its **click
spring**, the catch whose finger rests in the ratchet's teeth. On the balance cock, round the
upper shock setting: the **stud carrier** with the **stud** that holds the hairspring's outer
end, and the **regulator** with its long **index** arm and the two **regulator pins** the spring
passes between.

The plate and bridges are rhodium-plated (silver), the plate rougher than the bridges so their
edges show; the settings, winding works and regulator are polished steel, the screws blued
steel ([Blued steel](blued-steel.md)) and the jewels ruby
([Materials and lighting](materials-and-lighting.md)).

## How to use it

Movement → Frame shows or hides the plates and bridges, with everything set in them, in every window (on by default, kept between
launches). With it off, the back shows the bare train as before. For still images:

```
.build/release/Lepine --render back.png --frame off     # without the plates, bridges and everything set in or on them
```

`--frame` takes `on` (the default) or `off`, whatever the window's setting.

## How it works

**Slabs.** Each part is a stack of **slabs** (`FramePart`): a flat region between two heights.
A plate's **sinks** (pockets the wheels turn in) and a bridge's **reliefs** (its underside cut
away where a wheel passes) and **recesses** (its top cut down for the ratchet and crown wheels)
are where one slab's region is smaller than the next. For example, the main plate has slabs
between z −2.25, −1.75, −1.65, −1.35, −1.0, −0.67, −0.5 and 0; the barrel's deep sink
(radius 8.17 mm round its axis, floor −1.65) is cut out of every slab from −1.65 up.

A bridge is written as its outline less its **cuts** (`FramePart.Cut`): each a region removed
between two heights (a hole, a relief, a recess, a screw sink, the chamfer round a jewel's
hole). The slabs are found from them: one between each pair of heights where a cut starts or
ends, each the outline less every cut spanning it. For example, the train-wheel bridge is its
wedge less the jewel holes (0 to 1.96), the center-wheel relief (0 to 1.31), the fourth wheel's
and the balance's (0 to 0.3), a 0.15 mm chamfer round each jewel hole and its two screw sinks
(from 1.0 up, chamfered from 1.78).

**Regions.** A region (`FlatRegion`) is circles and polygons joined, overlapped and cut, so a
bridge is a few measured corners and radii, not a traced outline. It answers "is this point
inside" exactly through a signed distance, which the tests use directly.

**Meshes.** Geometry traces each slab's region into outlines by marching squares on a 0.02 mm
grid (`RegionContour`): the boundary is placed by interpolating the signed distance along each
grid cell's edges, then thinned to within 0.002 mm and sorted into outer boundaries and holes.
Each loop starts at its lowest grid crossing, so the outlines, and every render, come out the
same on each run. Blocks of 16 × 16 cells far from the boundary are skipped. Each outline is
extruded between the slab's heights (`Extrusion`), and a part's slabs are joined into one mesh,
built once at start-up and drawn unmoved. A turned part (a jewel) is spun from its cross-section
instead (`TurnedShape`), one closed surface.

**What sits where.** The plate: Ø 36.60 mm, z −2.25 to 0. The bridges stand on its back face
(z 0) and reach 1.95 mm (the train-wheel bridge 1.96); the balance cock reaches 1.25 and stands
on the plate only away from the balance, its arm 0.75 above the plate over the balance and
hairspring. The pallet bridge sits in the plate's balance pocket, z −1.0 to −0.4, its underside
cut away over the fork's lever. Every arbor that turns in jewels passes through a hole in the
plate below and a bridge above (the minute wheel turns on a stud, the hour wheel round the
cannon pinion).

**Jewels** (`Jewels`). A hole jewel is a ruby ring round its arbor, its hole the arbor's radius
plus 0.02 mm, with a chamfered outer edge and a stepped **oil sink** in the face away from the
wheel. The third, fourth and escape jewels sit in the plate's holes below (Ø 1.2 mm, z −1.99
to −1.67), the center's higher up (Ø 2.0, z −1.15 to −0.72), and the bridges'
holes above (Ø 1.8 to 2.5 mm, about z 1.32 to 1.77), each top a little below the bridge's back;
the pallet arbor's in the plate and the pallet bridge. A **cap jewel** is a disc, chamfered on its outward edge as the hole jewels are. Jewels
are **turned** (`FramePart.Turning`): a stack of rings about the arbor's axis, drawn by spinning
the cross-section (`TurnedShape`) as one closed surface, since clear ruby would show the faces
stacked slabs leave inside; their slabs, one per ring, are what the tests read
([Ruby jewels](ruby.md)).

**Shock settings** (`ShockSettings`). Stepped steel rings in the plate's and the cock's radius 1.22 mm
holes round the balance staff. Each holds a hole jewel the pivot passes through, a cap jewel
just beyond the pivot's end and a lyre spring over it; the upper one has a rim 0.47 mm proud of
the cock round a cup of radius 1.13 mm. The lyre spring is a stand-in: an open ring with a bar across.

**Winding works** (`WindingWorks`). They turn only while the watch is wound, which isn't
modeled, so they stand still and are frame parts. The ratchet wheel (56 teeth, tips at radius 6.865 mm,
z 1.2 to 1.9) sits on the barrel arbor's end in the bridge's radius 7.3 mm recess; the crown
wheel (35 teeth, tips at radius 4.49 mm, z 1.15 to 1.85), 10.68 mm away, in its radius 4.6 mm
recess. Their teeth are
measured as the tooth's width at several radii and drawn with each flank 0.01 mm back from the
model's, which touch. The crown wheel's turn is set from the ratchet's as two meshing wheels
roll, so a crown tooth stands in a ratchet gap. A wheel is one tooth repeated
(`FlatRegion.toothed`): its distance looks only at the nearest three teeth, so 56 teeth cost
no more to trace or test than one. The click (z 1.15 to 1.7) is a few measured corners, cut back
from the ratchet's tips, with a finger drawn into one gap; its spring is a wire on an arc of radius 2.22 mm
round a point 0.5 mm from the click's screw, in an open groove under it (z 0.95 to 1.15). The bridge's click recess
is the click and its screw's head grown by 0.05 mm (`FlatRegion.grown`).

**Regulator** (`Regulator`). Steel rings round the upper shock setting's rim, inner edge
2.05 mm: the stud carrier (z 1.27 to 1.37) with an arm out to the stud, a post 0.4 mm across
round the spring's end (from z 0.17) under a block; the regulator (z 1.37 to 1.57) with a short
arm carrying two pins 0.15 mm across, 0.01 mm either side of the spring's outer arc at −121.9°,
and a long index arm reaching 6.78 mm out. The rings stand round the setting's rim, below its
top (1.72), 0.02 mm above the cock's back (1.25), and reach beyond the cock's boss to the stud
and pins.

**Screws** (`Screws`). Only the head: a disc with a chamfered top edge and a slot cut across,
sitting on the floor of its sink. Each screw names its bridge, and the bridge cuts the screw's
sink (and, for all but the pallet bridge's, its chamfer, drawn as one step) from `Screws.sinks(in:)`. Barrel-bridge heads are
Ø 2.4 mm from z 0.8 to 1.8; train-wheel-bridge 1.0 to 1.6; the cock's 0.5 to 1.1; the pallet
bridge's Ø 1.9 mm from −0.65 to −0.30, 0.1 mm proud of it. The ratchet and crown-wheel screws
(Ø 2.9 mm) sit in Ø 3.0 mm sinks in their wheels, the click screw (Ø 2.5 mm) on the click; the
ratchet's and click's heads stand 0.05 and 0.09 mm above the bridge.

## Files

- `Sources/Movement/FlatRegion.swift`: regions and their signed distance.
- `Sources/Movement/FramePart.swift`: a part as slabs, as an outline less cuts, or turned
  (rings about an axis).
- `Sources/Movement/MainPlate.swift`: the plate's holes, sinks and recesses.
- `Sources/Movement/Bridges.swift`: the four bridges' outlines, holes, reliefs and recesses.
- `Sources/Movement/Jewels.swift`, `ShockSettings.swift`, `WindingWorks.swift`, `Regulator.swift`,
  `Screws.swift`: what is set in or on the plates and bridges.
- `Sources/Movement/Frame.swift`: the list of frame parts (plates and bridges, then the
  fittings) and their height range.
- `Sources/Movement/FlatRegion.swift`: also the grown and toothed regions.
- `Sources/Geometry/RegionContour.swift`: marching squares, thinning, holes.
- `Sources/Geometry/FramePartShape.swift`: slabs to meshes; `TurnedShape.swift`: turned parts.
- `Sources/LepineApp/MovementScene.swift` (drawing, materials), `LepineApp.swift` (Movement → Frame),
  `MovementView.swift` (passes the setting to each window), `RenderCommand.swift` (`--frame`).
- `Tests/MovementTests/FrameFittingTests.swift`, `WindingWorksTests.swift`, `RegulatorTests.swift`;
  `Tests/GeometryTests/FrameClearanceTests.swift`; `RegionContourTests.swift`; `FlatOutlines.swift` (`filled`, points
  covering a flat shape); `Tests/AppTests/ReferenceImageTests.swift` with
  `References/back-ring-no-frame.png`; `Tests/AppTests/RenderCommandTests.swift`.

## How it was checked

- `FrameFittingTests.movementHasSeventeenJewels`: 14 jewels in the frame, plus the impulse pin
  and the two pallet stones, the only ruby train parts.
- `FrameFittingTests.arborTurnsInAJewelAtEachEnd`: each of the center, third, fourth, escape,
  pallet and balance arbors has one hole jewel below its wheels and one above, the arbor passing
  through each and 0.01 mm clear of its hole; the balance's cap jewels are beyond the pivots'
  ends and within 0.1 mm of their hole jewels.
- `FrameFittingTests.fittingsSitInEmptyHoles`: no plate, bridge or other fitting reaches into
  a jewel, setting, spring, screw head, winding-works or regulator part (a 0.02 mm grid,
  0.005 mm inside each).
- `FrameFittingTests.screwHeadsRestOnTheirBridges`: each screw's bridge (or wheel, or click) has
  a face at the head's underside, with material under it.
- `WindingWorksTests.crownAndRatchetWheelsInterlock`: the tip circles overlap by over 0.4 mm, a
  crown tooth reaches 0.3 mm inside the ratchet's tips, and no crown point comes within 0.01 mm
  of the ratchet (points every 0.004 mm round the mesh). `clickRestsInARatchetGap`: the finger
  reaches within 0.2 mm of the ratchet's root and keeps 0.01 mm from its teeth.
  `eachWheelHasItsScrewOnItsAxis`.
- `RegulatorTests.pinsStandEitherSideOfTheSpring`: at each of the hairspring's 61 shapes, one pin
  inside its arc and one outside, each 0.005 mm clear of the strip, the strip crossing between
  them. `studHoldsTheSpringsEnd`: the strip's end and its last 0.1 mm in the stud's post, the
  rest of it clear of the post.

- `FrameClearanceTests.turningPartsClearTheFrame`: every turning part, as the disc it sweeps
  (the balance included), and the hairspring keep 0.01 mm clear of every slab at their heights
  (the hairspring's disc against everything but the stud and pins, which `RegulatorTests`
  checks against its true shape).
- `FrameClearanceTests.palletForkClearsTheFrameAcrossItsSwing`: the fork's pieces by their true
  outlines, from 1° beyond one banking to 1° beyond the other, keep 0.01 mm clear.
- `FrameClearanceTests.everyArborIsHeldBelowAndAbove`: each arbor but the minute and hour wheels
  (the barrel included, in its brass bearing) has a slab below and one above with a hole at its axis and material on a 2 mm circle round it.
- `FrameClearanceTests.frameMatchesETAsSize`: Ø 36.60 mm, nothing reaching past the plate, and
  a height within 0.3 mm of ETA's 4.50 without exceeding it (4.29 mm, to the click screw's top).
- `FrameClearanceTests.framePartIsAClosedSolidThatFollowsItsShape`: every slab of every part is
  closed and faces outwards, and every outline point lies within 0.01 mm of its region's edge.
- `ReferenceImageTests`: `back-ring`, `dial-ring` and `dial-none` show the frame with its jewels,
  settings and screws (approved by the owner, step 6b; `back-ring` again with the winding works
  and regulator, step 6c);
  `back-ring-no-frame` is the back with the frame off, re-made with each lighting change since. `RenderCommandTests.frameIsShownUnlessTurnedOff`.
- `RegionContourTests.eachLoopStartsAtItsLowestPoint`: a ring with a tab traces into one
  outer boundary and one hole, each starting within a grid step of its lowest point. Loops used
  to start at a dictionary's first key, which Swift's per-process hash seed reorders, so two
  `--render`s of the same scene differed in up to about 70 pixels; now four views rendered three
  times each give identical files (one-off, 2026-12-05).
- Back, flat-back and dial-side renders at 10:08:30 looked at beside the CAD model's renders.
- The third wheel's sink shrunk from 4.75 to 4.4 mm: `turningPartsClearTheFrame` failed,
  naming the third wheel and the plate's slabs (one-off, step 6a).
- The third arbor's upper jewel hole narrowed to 0.285 mm and the balance cock's screw sink
  removed: `arborTurnsInAJewelAtEachEnd`, `fittingsSitInEmptyHoles` and
  `screwHeadsRestOnTheirBridges` failed, naming them (one-off, step 6b).
- Back and dial-side renders at 10:08:30, at 1280 × 800 and cropped from 3200 × 2000 round the
  balance and the train-wheel bridge, looked at: jewels, oil sinks, settings, slots and sinks
  where expected. Rendering with the frame off still gives the stored image byte for byte
  (one-off, step 6b).

- The flanks' 0.01 mm set-back removed: `crownAndRatchetWheelsInterlock` failed, the crown
  wheel 0.0004 mm from the ratchet (one-off, step 6c).
- Back and flat-back renders at 10:08:30, cropped from 3200 × 2000 round the click and the
  balance cock, looked at beside the CAD model's height maps: wheels meshing, the click's finger
  in a gap, the spring in its groove, the regulator's arms reaching the pins and the stud
  (one-off, step 6c).

## Not checked

- Plates and bridges against each other (a bridge against the plate): they touch at faces by
  design, and nothing checks they don't overlap elsewhere. Fittings are checked against
  everything (`fittingsSitInEmptyHoles`).
- Jewel and screw sizes against the CAD model: compared by eye only.
- How closely the drawn outlines follow the CAD model's: compared by eye only.
- Movement → Frame in the window: tried by hand.

## Known limits

- Sinks and recesses are circles and slots round the arbors; the model's are irregular and in
  places at several depths (each is drawn at its deepest). Hidden under the bridges except
  round the balance.
- Not drawn yet: the keyless works' recesses on the dial side, the winding stem's slot, steady pins, the screws' shanks and threaded holes, and the plate's edge lip.
- Each train and pallet arbor (not the balance staff, which has pivots) is one cylinder to its
  end, not a thin pivot, so their jewels' hole radii (0.155 to 0.62 mm) are wider than the
  model's (0.075 to 0.325), and the arbors' ends stand a little above the upper jewels.
- The screws' slot angles are chosen, not measured; the winding works' screws are slotless
  domes on the model.
- The winding works stand still: winding isn't modeled. Their top bevels are left off, and the
  ratchet and crown wheel are solid under their screws (the model has a core and holes there).
- The regulator pins are a pair of round pins; the model's are one slotted post. The stud's
  block and the arms' widths are fitted to the model by eye.
- Oil sinks and chamfers are steps, not cones or curves; the lyre springs are stand-ins.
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
- **Jewels turned** (step 12-2): see [Ruby jewels](ruby.md), "Decisions".
- **Jewels, settings and screws are frame parts**, like the bridges (slabs, or turned for the
  jewels), not train parts:
  they don't move, they show and hide with Movement → Frame (so frame-off still draws exactly the
  old scene), and the frame's clearance tests check them against every moving part (step 6b).
- **Bridges written as an outline less cuts**, so adding a screw sink or a chamfer is one line,
  not a re-cut of every slab; cut heights are rounded to 1e-6 mm so two meant to meet don't
  leave a sliver slab (step 6b).
- **Jewel holes fitted to this model's arbors** (arbor radius + 0.02 mm), and the lower cap
  jewel stopped 0.01 mm short of the pivot's end (−2.05; its top at −2.06) where the model's reaches 0.05 mm into it (step 6b).
- **The balance's shock settings drawn**, though the plan didn't list them: the 6497-2 has
  Incabloc, and the balance's jewels need something to sit in (step 6b, owner 2026-12-05).
- **Screws: heads only**; the shank would sit hidden inside the bridge and plate (step 6b).
- **Movement → Frame, on by default**, because the bridges hide most of the train from the back
  (owner, 2026-12-05).
- **Winding works and regulator are frame parts**, not train parts: they don't move, they show
  and hide with Movement → Frame, and the frame's tests check them against everything (step 6c).
- **Ratchet 56 teeth, crown wheel 35**, as counted on the model: no source publishes the 6497's
  winding counts (step 6c, owner 2026-12-05).
- **Teeth set back 0.01 mm a flank**: the model's wheels touch where they mesh; this leaves
  about 0.02 mm (step 6c).
- **A wheel as one tooth repeated** (`FlatRegion.toothed`): one 900-corner polygon made the
  frame tests run for over ten minutes (step 6c).
- **The hairspring's disc check skips the stud and pins**, which stand in the circle it fills by
  design; `RegulatorTests` checks them against the spring's true shape at every shape drawn
  (step 6c).

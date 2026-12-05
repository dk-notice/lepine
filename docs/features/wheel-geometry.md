# Wheel geometry

## What it does

Builds the solid 3D shape of a toothed watch wheel from a handful of measurements: the number of
teeth, the module (tooth size), thickness, number and width of spokes, rim width, hub and arbor
hole diameters. The result is a closed triangle mesh, built once at start-up and drawn by the
renderer.

The same two building blocks, a flat outline with holes and a slab extruded from it, are meant
for the plates and bridges of step 6.

![Close-up of the teeth](../images/wheel-teeth.png)

## How to use it

```swift
import Geometry
import Movement

let mesh = WheelShape.mesh(for: SampleWheel.spec)        // positions, normals, triangle indices
let outline = WheelShape.outline(for: SampleWheel.spec)   // the flat shape, before extruding
let slab = Extrusion.mesh(of: outline, thickness: 0.2)    // any outline, any thickness
```

A `WheelSpec` (Movement) holds the measurements in millimeters. Its `pitchRadius` is
module × teeth / 2: two meshing wheels sit the sum of their pitch radii apart. A spec whose parts
can't fit (spokes wider than the hub, hub outside the rim, hole wider than the hub) stops the
program with a message naming the problem.

## How it works

**The tooth shape.** Watch wheels don't use the involute teeth of machine gears. Their teeth
follow the profile of the Swiss watch-industry standard NIHS 20-02: straight flanks below the
pitch circle, pointing at the center, and above it an ogive (a pointed arch). Here the ogive is
two circular arcs. Each arc's radius equals the tooth's thickness at the pitch circle, and each
is centered on the opposite flank's pitch point. They meet at a tip √3/2 × the tooth thickness
above the chord between the two pitch points (an equilateral "Gothic" arch), slightly less above
the pitch circle itself. The proportions, in modules:

| | Value |
|---|---|
| Tooth thickness at the pitch circle | 1.41 |
| Gap at the pitch circle | π − 1.41 ≈ 1.73 |
| Addendum (pitch circle to tip) | about 1.21 (1.214 for the sample wheel) |
| Dedendum (pitch circle to root) | 1.6 |

These are close to NIHS 20-02's values for wheels, not taken from its tables. The root between
teeth is a flat arc of the root circle, with no fillet.

**The outline.** `WheelShape.outline(for:)` walks round the rim counterclockwise. For each tooth
it goes up one flank, over the ogive and down the other flank, then along the root circle to the
next tooth. The holes go clockwise: one window between each pair of spokes, bounded by the inside
of the rim, the spokes' straight sides and the hub, plus the round arbor hole. One spoke points
along +Y when the wheel is at angle 0. Circles and arcs are cut into steps of at most 2°; each side of an ogive is
8 steps.

**Filling it with triangles.** `Triangulation` uses ear clipping, after David Eberly's
"Triangulation by Ear Clipping" (Geometric Tools). First each hole is joined to the outer
boundary by a bridge, a cut walked once each way, leaving one loop with no holes. Holes are
bridged rightmost first, from their rightmost point to the nearest boundary point, level with it or
to its right, that can be reached without crossing an edge. A point that an earlier bridge made appear twice is joined
through the copy whose corner faces the hole. Then corners whose triangle contains no other point
("ears") are cut off one at a time. If a whole lap finds no ear, which happens only with points
in a straight line, the flattest corner is cut. The method is slow (about n² for n points) but
runs once. The sample wheel has about 1,850 outline points; the whole `WheelShapeTests` suite,
which builds it several times, ran in 0.25 s in a debug build (one-off, step 2).

**The slab.** `Extrusion.mesh(of:thickness:)` puts the triangles at z = +thickness/2 (facing
+Z) and, reversed, at −thickness/2 (facing −Z), and adds a side wall along every loop. The
outline's directions put the material on the left of each loop, so each wall faces outwards.
Side-wall corners sharper than 30° get a crisp edge, with each face keeping its own normal; the
many small steps of a circle or an ogive are shaded smoothly.

## Files

- `Sources/Movement/WheelSpec.swift`, `SampleWheel.swift` (the step 2 wheel; its numbers are
  guesses until step 3 measures the real train)
- `Sources/Geometry/WheelShape.swift`, `Outline.swift`, `Triangulation.swift`,
  `Extrusion.swift`, `Mesh.swift`
- `Tests/GeometryTests/WheelShapeTests.swift`, `ExtrusionTests.swift`, `MeshChecks.swift`

## How it was checked

- `WheelShapeTests`:
  - The mesh is closed, with every edge used exactly once in each direction.
  - It has no NaN or infinite values, unit normals and no zero-area triangles.
  - Its volume equals the outline's area × thickness, which also shows the faces point outwards.
  - The outer boundary has one tip per tooth, crosses the pitch circle exactly twice per tooth,
    and reaches from the root circle to the tip circle.
  - The addendum is √3/2 × 1.41 modules.
- `ExtrusionTests`:
  - A square with a hole and an L shape triangulate to their exact areas, with every triangle
    counterclockwise.
  - The extruded square-with-hole is closed and holds area × thickness.
  - A second hole whose nearest point is the first hole's bridge end, placed both below and above
    it, gives a closed slab of the right volume.
- `SampleWheelTests` (Movement): the pitch radius is module × teeth / 2.
- Planting a missing side-wall triangle made the closed and volume tests fail (one-off, step 2).
- The "above" case of the second-hole test failed before the bridge fix and passes after it
  (one-off, step 2).

## Not checked

- Only the sample wheel's proportions are tested; other tooth counts and spoke counts are not.
- The tooth profile has not been compared with the NIHS 20-02 tables or with the GrabCAD model.

## Known limits

- Window corners are sharp, and tooth roots have no fillet; real wheels have both rounded.
- Spokes are straight bars; some real wheels have curved or tapered spokes.
- The tips are pointed. Real ogival teeth are often slightly rounded at the tip.
- Every edge of the slab is a sharp right angle: no chamfers or bevels yet.

## Decisions

- **Ogival (NIHS-style) teeth, not involute,** because that is what watch wheels use and it shows
  up close (Claude proposed, owner approved, 2026-12-04; step 2).
- **Every part as an extruded outline,** so the same tested triangulation and extrusion serve
  plates and bridges later. The rejected alternative was building each wheel region (teeth band,
  spokes, hub) as separate strips, which leaves T-junctions where they meet (step 2).
- **Ear clipping written here, not a library,** because the project takes no third-party
  dependencies (`CLAUDE.md`); it is short and checked by exact-area and closed-mesh tests
  (step 2).
- **`Mesh` stores Float positions and normals; outlines use Double.** The GPU wants Float; doing
  the 2D construction in Double keeps triangulation's tests for "on a line" reliable (step 2).
- **Crease angle 30°** between sharp and smooth side-wall shading (step 2).

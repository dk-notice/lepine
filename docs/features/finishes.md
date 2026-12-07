# Finishes

## What it does

The flat faces of the main plate, the bridges and the wheels carry the machined finishes of a
decorated movement:

| Finish | Where | What it looks like |
|---|---|---|
| **Côtes de Genève** | Bridges and balance cock | Parallel stripes 2 mm wide, running unbroken from one bridge to the next; each stripe catches the light differently across its width |
| **Perlage** | Main plate, both sides | Overlapping spots 0.6 mm in radius, 0.7 mm apart in rows, each with a swirl of light |
| **Circular graining** | Gilt wheels (every toothed brass part), ratchet and crown wheels | Rings round the wheel's axis: a highlight along a radius that turns with the wheel |

The highlights move across the patterns as the watch is turned. Sides, edges, screws, jewels,
pinions, the balance and the hands stay ungrooved; the screws, hands and hairspring are blued
instead ([Blued steel](blued-steel.md), switched in the same menu).

![Côtes de Genève on the bridges, perlage on the plate, graining on the winding wheels](../images/finishes-back.png)
![Perlage on the dial side, with no dial](../images/finishes-dial.png)

## How to use it

**Movement → Finishes** has a switch for each: Côtes de Genève, Perlage, Circular Graining (and
Blued Steel, [its own page](blued-steel.md)). All are on by default; a part whose finish is off goes back to its plain look. The switches
are kept between launches.

```
swift run Lepine --render frame.png --finishes none           # every part plain, steel unblued
swift run Lepine --render frame.png --finishes cotes,perlage  # no graining or bluing
```

`--finishes` takes `all` (the default), `none`, or names from `cotes`, `perlage`, `graining` and
`bluing` joined by commas.

## How it works

- **A finish is a pattern of grooves, not geometry.** Machining leaves grooves far too fine to
  model. What they do to light is stretch reflections across them: the surface is rougher
  across the grooves than along them (anisotropy). The pattern shows because the grooves'
  direction changes from place to place. So each pixel works out the grooves' direction at its
  point, from its position in the part's own frame (where the flat faces lie in x and y), in
  `MeshShading.h`. There are no textures, so the pattern stays sharp at any zoom.
- **The patterns** (`cotesDeGeneveGrooves`, `perlageGrooves`, `circularGrooves`):
  - *Côtes de Genève:* each stripe is cut by a turning abrasive disc moved along it, so its
    grooves are arcs of the disc's rim crossing the stripe. A point a distance u from its
    stripe's middle lies on the arc of a disc centered √(R² − u²) behind it, with disc radius
    R = 1.25 mm, and the groove follows that arc. The stripes run along (1, 0.45) in the main
    plate's frame. The bridges are drawn in that frame, so the stripes continue across them.
  - *Perlage:* spots on a 0.7 mm grid, made row after row and left to right, each covering the
    ones before. A point takes the circular grooves of the last spot that covers it. Toward a
    spot's center the grooves fade out (within 0.1 mm), since circles that small have no
    direction.
  - *Circular graining:* circles round a center: the arbor (0, 0) for a wheel on an arbor, and
    `FramePart.wheelCenter` for the fixed ratchet and crown wheels. They fade out within 0.3 mm
    of the center.
- **Only flat faces** are finished: faces whose normal lies along the part's own z. Sides and
  edges stay plain.
- **Studio light** (`StudioLight.h`, with and without ambient occlusion): the studio is read
  along the mirror direction of Filament's *bent normal*, the normal tilted across the grooves
  towards the viewer by the anisotropy, scaled down below roughness 0.2 (`saturate(5 · roughness)`) (Filament, "Anisotropic specular BRDF", after McAuley).
  The level of blur is still set by the roughness.
- **Ray tracing** (`RayTracing.metal`): the surface pass stores the grooves as an angle in the
  surface's tangent plane (the normal image's fourth channel) and the anisotropy (the specular
  image's fourth channel). The tracer then reads roughness from the roughness image. Reflection
  rays are drawn from anisotropic GGX, rougher across the grooves, with roughness a · (1 ±
  anisotropy) as in Filament. They are drawn by stretching the slopes of GGX of roughness 1
  (Heitz 2014). A ray that leaves the movement reads the studio along the same bent direction as
  the studio light, so the two lightings agree where nothing is in the way. A part hit by a ray
  works out its own grooves from the hit point taken back into its frame.
- **Which part gets which** (`MovementScene.material`, App): the main plate's rhodium gets
  perlage at anisotropy 0.6, the bridges' rhodium Côtes de Genève at 0.7, and the gilt wheels
  and the steel winding wheels graining at 0.6. Roughness and color stay as before, so
  switching a finish off gives exactly the old material. `Material.finish` and
  `Material.anisotropy` carry it to the GPU (`DrawUniforms`, `InstanceData`).

## Files

- `Sources/Renderer/MeshShading.h` (patterns, `brushing`, `specularDirection`), `StudioLight.h`,
  `Shaders.metal`, `RayTracing.metal`, `Material.swift` (`Material.Finish`), `FrameRenderer.swift`,
  `SceneAccelerationStructures.swift`, `RayTracedLighting.swift`
- `Sources/LepineApp/Finishes.swift`, `MovementScene.swift`, `LepineApp.swift` (Movement → Finishes),
  `MovementView.swift`, `RenderCommand.swift` (`--finishes`)
- `Sources/Movement/FramePart.swift` (`wheelCenter`), `WindingWorks.swift`
- `Tests/RendererTests/FinishTests.swift`, `RayTracingTests.swift`;
  `Tests/AppTests/FinishAssignmentTests.swift`, `RenderCommandTests.swift`, `ReferenceImageTests.swift`

## How it was checked

- `FinishTests` (drawn without antialiasing, so each pixel shows the point at its center) (a floor seen from 45° above, from 42 mm through a 0.25 rad lens, studio light):
  - `cotesDeGeneveStripesRepeatAtTheirWidth`: across the stripes, points 2 mm apart differ by
    under 0.4 times as much as points 1 mm apart (measured 0.036 against 0.24).
  - `perlageSpotsRepeatAtTheirSpacing`: the same at 0.7 mm, along x and along y (measured 0.017
    against 0.080, and 0.028 against 0.111).
  - `circularGrainingVariesRoundItsCenter`: brightness round a 1 mm ring varies over 3 times as
    much as on a plain floor (measured 0.62 against 0.08).
  - `sidesStayPlain`: a block's side looks the same with each finish as plain.
- `RayTracingTests`: `rayTracedLightMatchesTheStudioWhereNothingIsInTheWay` takes three finished
  floors as well, and `finishedFloorsMatchTheStudioFromAnAngle` checks them from 45°. In both,
  ray-traced and studio-lit pixels are within 2 levels.
- `FinishAssignmentTests`: perlage on the main plate, Côtes on the four bridges, graining on the
  winding wheels centered on their axes and on the toothed gilt wheels only; screws, jewels and
  settings plain; each finish switches off alone; with none on, every material is the old one.
- `RenderCommandTests.finishesTakeAllNoneOrNames`.
- `ReferenceImageTests`: six of the seven images re-made with the finishes and shown to the
  owner before replacing them; `dial-full` was unchanged, since the full dial hides every
  finished part.
- Faults planted one at a time, each failing its test: stripes 2.6 mm wide in the shader; the
  tracing ignoring the grooves (the straight-down match test caught perlage and graining but
  not Côtes, so the 45° test was added, which caught all three); sides finished too; graining
  grooves all one way (one-off, step 7c-1).
- With the finishes off, the scene matched all seven old reference images within the test's
  tolerance (one-off, step 7c-1).
- The window opened with the finishes, ray-traced with accumulation; two captures 1.5 s apart
  differed, and it printed nothing. A `--ray-tracing window --denoiser metalFX` render showed
  no faults on finished parts (one-off, step 7c-1).

## Not checked

- GPU time the finishes add: timings with the owner's copy of the app running beside it varied
  more than the difference (1.9 to 5.9 ms for the same run), so it wasn't measured.
- Movement → Finishes in the running window: desktop-control tools can't drive the bare executable,
  so the menu is tried by hand.
- How close the look is to real Côtes de Genève and perlage: judged by eye against memory of
  photographs, not measured.

## Known limits

- Pattern sizes (stripes 2 mm, disc 1.25 mm, perlage 0.7 mm apart and 0.6 mm in radius) and
  strengths (0.6, 0.7) were chosen by eye. No published measurements were found.
- The finishes have no relief: real Côtes leave a faint step between stripes, and perlage a
  slight dip in each spot.
- Zoomed far out, perlage and stripes become smaller than a pixel and can shimmer; in the window
  temporal antialiasing averages it ([Antialiasing](antialiasing.md)), not compared by eye.
  MetalFX's denoiser softens perlage to a faint texture.
- The groove angle is stored against a tangent frame chosen from the normal (`frameAround`), which
  switches its reference axis where the normal is 2.6° from ±Z (z = 0.999). A finished face tilted
  right at that angle could get different frames in the surface pass and the tracer, and wrong
  grooves when ray-traced. Every finished face of the 6497 faces exactly ±Z.
- Only faces flat in the part's own frame can be finished: no finish on curved surfaces.

## Decisions

- **Grooves worked out per pixel from position, not textures or normal maps** (step 7c-1):
  meshes carry no texture coordinates, and a texture blurs when zoomed in. The anisotropy
  carries the grooves' effect; their direction carries the pattern.
- **Finishes as a decorated 6497:** Côtes de Genève on bridges and cock, perlage on the plate,
  circular graining on the gilt and winding wheels (owner, 2026-12-05; step 7c-1).
- **One switch per finish in Movement → Finishes, all on by default** (owner asked, 2026-12-05). A
  per-part choice of finish is part of the customization idea in `docs/ideas.md`.
- **The grooved finishes don't change roughness or color**, only add grooves, so a switched-off
  finish is exactly the step 7a material (step 7c-1). Bluing, in the same menu, does change
  color ([Blued steel](blued-steel.md)).
- **Côtes laid out in the main plate's frame**, so the stripes run across the bridges as one
  pattern, as on a real movement (step 7c-1).
- **The G-buffer keeps the grooves in spare channels** (the angle in the normal image's fourth
  channel, the anisotropy in the specular image's), because all eight color attachments are in
  use. The tracer reads roughness from the roughness image instead (step 7c-1).

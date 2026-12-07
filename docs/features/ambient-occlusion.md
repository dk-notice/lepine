# Ambient occlusion

## What it does

Without ray tracing, the studio light reaches every surface as if it stood alone, so gaps,
overhangs and the plate under a wheel are as bright as open faces. Screen-space ambient occlusion
darkens each point by how much of its sky the surfaces the image shows near it hide: the plate
under the wheels and the balance, the jewel settings in their sinks, the screws' slots, the roots
of teeth. A polished surface's reflection darkens only where it points into a nearby part, so
a plate stays bright beside a raised part whose edge its reflection passes. It can't show
reflections of other parts: steel still mirrors the studio, not the gilt wheels beside it.

It is the window's picture with Lighting → Ray Tracing off, and `--render`'s with `--ray-tracing off`,
together with the softbox's and lamps' cast shadows ([Cast shadows](cast-shadows.md)).

![The escapement without ray tracing, with ambient occlusion](../images/ambient-occlusion-back.png)

## How to use it

In the window: **Lighting → Ray Tracing** off, then **Lighting → Ambient Occlusion** switches it on (the
default) or off (the studio light, with the cast shadows unless Lighting → Lamp Shadows is off). It is kept between launches, and greyed out while ray
tracing is on (ray tracing finds the same darkening, and more, itself).

```
swift run Lepine --render frame.png --ray-tracing off                          # with ambient occlusion
swift run Lepine --render frame.png --ray-tracing off --ambient-occlusion off  # without it (add --lamp-shadows off for the plain studio light)
```

`--ambient-occlusion` takes `on` or `off`, and only with `--ray-tracing off`. Like
`--ray-tracing window`, `--ray-tracing off` renders 60 frames as the window would and prints the
GPU time per frame, leaving out the first 4.

## How it works

The technique is ground-truth ambient occlusion (GTAO: Jimenez, Wu, Pesce and Jarabo, "Practical
Real-Time Strategies for Accurate Indirect Occlusion", Activision, 2016), laid out as Intel's
XeGTAO does it (Filip Strugar, 2021, MIT licence; the method is followed, no code copied). It is
done at half size because occlusion changes slowly across the image. Each frame,
`Lighting.studioWithOcclusion` runs four passes (`ScreenSpaceOcclusion`, `AmbientOcclusion.metal`):

1. **Distances** (`meshDistanceFragment`): the scene drawn at half the target's size, each
   pixel storing its distance from the camera (32-bit float; 0 where nothing is).
2. **Estimate** (`estimateOcclusion`): from each pixel's distance, the point it shows is rebuilt
   in the world (through the inverse of the very camera, jittered or not, that drew the
   distances), and its normal from the neighbors on the side whose distance is closer to its own
   (so a pixel at a part's outline takes its slope from its own part). Then:
   - **Two slices**, planes through the camera ray along two directions across the image at
     right angles. In each, six steps on either side (crowded towards the pixel, out to 3 mm or
     48 half-size pixels) find the highest surface on each side: the horizons. A sample's pull
     fades over the last 30% of the reach. Each sample's distance is blended from the four
     pixels round it, so it lies exactly on its slice (the nearest pixel only, at an outline).
     GTAO's formula gives the cosine-weighted sky between the horizons, divided by what the same
     two slices give with nothing in the way, so an open surface is exactly 1 in every pixel.
     The slices are turned differently in each pixel of a 4 × 4 block (a Bayer ordering).
   - **A third slice aimed along the reflection** off the rebuilt normal, so the reflection lies
     in its plane: the share of a cone reaching 6° either side of the reflection that lies
     between its horizons is the mirror visibility.
3. **Blur** (`blurOcclusion`, twice: across, then down): a Gaussian over 9 samples of both
   values that only takes samples within 2% of the pixel's distance, so a wheel's occlusion
   doesn't spill onto the plate behind it. It is wider than the 4 × 4 block, so it averages the
   16 slice turns into a smooth result.
4. **Lighting** (`meshOccludedFragment`, or `meshOccludedMotionFragment` when antialiased over
   time or with depth of field on, which also writes motion vectors and depths): the usual studio-lit pass at full size
   (`StudioLight.h`, shared with the plain one), reading both values from the four nearest
   half-size samples, weighted by nearness and by how close their distance is to the pixel's own.
   Diffuse light is multiplied by the visibility (with Lighting → Lamp Shadows on, only the rest of
   the studio's light: the softbox's and lamps' shares have their own shadows). Reflections of
   polished surfaces (roughness 0.2 and under) by the mirror visibility; of rough ones (0.6 and
   over) by Lagarde and de Rousiers's "specular occlusion" from the visibility (Moving Frostbite
   to PBR, 2014); between, a blend. Nearly every part is metal, so this is what shows.

## Files

- `Sources/Renderer/ScreenSpaceOcclusion.swift`, `AmbientOcclusion.metal`, `StudioLight.h`;
  changes in `Lighting.swift`, `FrameRenderer.swift`, `Shaders.metal`
- `Sources/LepineApp/RenderCommand.swift` (`--ambient-occlusion`, the timing for
  `--ray-tracing off`), `LepineApp.swift` (Lighting → Ambient Occlusion)
- `Tests/RendererTests/AmbientOcclusionTests.swift`; `Tests/AppTests/ReferenceImageTests.swift`
  (`back-ring-occlusion`), `RenderCommandTests.swift`; `scripts/render-references.sh`,
  `scripts/gpu-tests.txt`

## How it was checked

- `AmbientOcclusionTests` (a floor seen straight down from 10 mm, unless said):
  - `aLoneFloorKeepsTheStudioLight`: a matte and a mirror floor alone, with and without
    occlusion, differ by at most 2 levels per channel. It caught three real faults while GTAO
    was written: samples taken from the nearest pixel stray off their slice and rise above an
    open floor's horizon; two slices' estimate, exact only on average, rippled round 1 and was
    clamped (an open floor 1 to 5% darker at the edges); the reflection tested in slices that
    don't contain it (an open mirror floor up to 5% darker seen at an angle).
  - `theFloorBesideAWallGoesDarkAndOpenFacesDoNot`: beside a block 1 mm high, the floor goes
    12% darker with occlusion and 14% ray-traced (the test asks for at least half of ray
    tracing's darkening); the floor 8 mm away and the block's top stay within 1%.
  - `aRaisedThinPlateLeavesNoHaloBesideIt` (step 13b-2, from the dark halos SAO drew on the
    back: Decisions): a 0.3 mm plate held 0.3 mm above a matte, a mirror and a polished floor. Beside its edge
    ray tracing darkens them 7%, 0% and 0.2%; SAO 19%, 13% and 25% (the test failed); GTAO 7%,
    0% and 0%.
  - `aMirrorDarkensWhereItReflectsAWall` (step 13b-2): a mirror floor seen from low down beside
    a dark wall 3 mm high mirrors the wall: 71% darker ray-traced, 85% with occlusion; farther
    out, where the reflection clears the wall, unchanged. With the reflection's slice switched
    off it fails (unchanged beside the wall too) (one-off, step 13b-2).
- `ReferenceImageTests`: `back-ring-occlusion`, the back with ambient occlusion and cast shadows
  (re-made for GTAO, approved by the owner, 2026-12-07).
- `RenderCommandTests.ambientOcclusionCanBeTurnedOffWithoutRayTracing`.
- Faults planted one at a time, each failing the wall test: the occlusion never applied; the blur
  and the upsampling ignoring distance, so occlusion bleeds across edges (one-off, step 7b-3).
- The reach against ray tracing, on the wall and thin-plate tests: at 2 mm (SAO's) the wall's
  floor went only 4% darker; 3 mm fading over its last 60% (XeGTAO's) 10%, over 30% 12%; 4 mm
  about the same as 3 (one-off, step 13b-2).
- Stills at 2560 × 1600 against the ray-traced still, looked at: the back seen low across it
  (control channel `camera yaw 0 pitch 0.2 distance 40`), where SAO drew dark halos round the
  balance cock's index and the click; the back at the default view; the dial side; and a low,
  close view of the balance. The halos are gone. GTAO's first specular occlusion (a cone round
  the "bent normal") blackened a wedge along the balance cock's edge, so it was replaced by the
  reflection's own slice (one-off, step 13b-2).
- GPU time of the occlusion's estimate and blur, control channel `stats` at 2560 × 1600 and 120
  fps on an M4 Max, the same window, the app built from `main` and from the branch: SAO
  0.56–0.57 ms, GTAO 0.92–1.10 ms (one-off, step 13b-2).
- GPU time per frame with SAO, `--render` on an M4 Max with nothing else using the GPU (one-off, step 7b-3):

  | Size | Plain studio | With occlusion | Ray-traced, accumulation |
  |---|---|---|---|
  | 2560 × 1600 (the default window, Retina) | 0.6–0.9 ms | 0.8 ms | 2.1 ms |
  | 4080 × 2422 (a large window, Retina) | 1.5 ms | 2.2 ms | 4.5 ms |

  A first version drew four full-size images (diffuse and specular light, normal, distance) and
  applied the occlusion in a compute pass: 2.8 to 3.0 ms at 4080 × 2422, against 1.7 ms plain in
  the same runs (1.2 ms more), so it was rebuilt at half size.

## Not checked

- How it looks in the running window while turning the movement: screen-space occlusion changes
  as parts come into and leave the image, so an edge's shade can shift as the view turns. It is
  tried by hand.
- The fans and the Mac's heat: GPU time is measured, the power the GPU draws isn't (it can be
  watched with `sudo powermetrics --samplers gpu_power`).

## Known limits

- It only knows what the image shows: a part just outside the frame, or hidden behind another,
  occludes nothing, and the plate's shade under a bridge's edge changes as the view turns.
- No reflections of other parts. With Lighting → Lamp Shadows off, the lamps' and the softbox's light
  is darkened, not shadowed: there is no direction to the shade. With it on (the default), it
  darkens only the rest of the studio's light, and the lights cast shadows
  ([Cast shadows](cast-shadows.md)).
- Up close the 3 mm reach covers more than 48 half-size pixels, and then it reaches less than
  3 mm.
- A horizon takes every part as solid down to the surface: light that would pass under a raised
  part is taken as blocked. Against ray tracing this made no visible difference on the
  movement, so GTAO's thickness heuristic, considered, wasn't added.
- The reflection is tested along one direction, 6° either side, so a rough part's reflection
  uses the visibility instead (Lagarde's rule), which doesn't know which way it points.
- The reflection tested is off the normal rebuilt from the half-size distances, not the part's
  own normal: on a small curved polished part (a screw's dome, a wheel's rim) the two can differ,
  and its reflection can be judged open or blocked in a slightly wrong direction. Not seen in the
  stills compared with ray tracing.
- A part thinner than a half-size pixel (a hairspring coil, seen from afar) isn't in the
  distances image and gets no occlusion.
- A polished part's reflection that points into a nearby part goes dark, where ray tracing
  shows that part mirrored, often brighter (the mirror-and-wall test: 85% darker against 71%).

## Decisions

- **A non-ray-traced picture that looks as good as possible** (owner, 2026-12-05): ray tracing in
  the window ran the fans. Ray tracing stays the window's default, decided after seeing this
  and the timings (owner, 2026-12-06).
- **Screen-space ambient occlusion, not shadows baked once at start-up** (step 7b-3): the plates
  and bridges have too few vertices to hold baked shading, and moving parts would need it
  recomputed.
- **GTAO, not SAO** (step 13b-2): SAO darkened reflections whichever way they pointed, which drew
  dark halos on polished plates beside raised parts (25% where ray tracing has 0.2%), and its
  strength was a tuning knob. GTAO's horizons are exact for the image they see and match ray
  tracing without one. SAO was removed, not kept as a choice.
- **Polished reflections by a slice along the reflection, not GTAO's bent-normal cone** (step
  13b-2): the cone blackened reflections beside the balance cock's edge that point back past it.
  The extra slice costs about a third more in the estimate.
- **Half size, from distances only** (step 7b-3): with full-size layers SAO cost 1.2 ms more a
  frame at 4080 × 2422, against 0.7 ms at half size, for the same look.
- **A 4 × 4 interleaved turn of the slices, not a per-pixel hash** (step 7b-3, kept in 13b-2):
  SAO's hash left blotches on the plate under the balance.
- **3 mm reach, fading over its last 30%** (step 13b-2): set against ray tracing in the wall
  and thin-plate tests (12% against 14%, 7% against 7%). SAO's 2 mm gave GTAO only 4%. The
  earlier tries of 4 and 5 mm with SAO (owner, 2026-12-05) smudged the dial ring and plates;
  those smudges were probably SAO's darkened reflections too (a guess, not re-checked).
- **Lighting → Ambient Occlusion, on by default, off for the plain studio light** (step 7b-3): a
  debugging aid to compare, like Lighting → Denoiser's None.

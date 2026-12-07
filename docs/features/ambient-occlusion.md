# Ambient occlusion

## What it does

Without ray tracing, the studio light reaches every surface as if it stood alone, so gaps,
overhangs and the plate under a wheel are as bright as open faces. Screen-space ambient occlusion
darkens each point by how enclosed it is by the surfaces the image shows near it: the plate
under the wheels and the balance, the jewel settings in their sinks, the screws' slots, the roots
of teeth. It gives the picture depth for about half of ray tracing's GPU time in a large window (4080 × 2422). It can't show
reflections of other parts: steel still mirrors the studio, not the gilt wheels beside it.

It is the window's picture with View → Ray Tracing off, and `--render`'s with `--ray-tracing off`,
together with the softbox's and lamps' cast shadows ([Cast shadows](cast-shadows.md)).

![The escapement without ray tracing, with ambient occlusion](../images/ambient-occlusion-back.png)

## How to use it

In the window: **View → Ray Tracing** off, then **View → Ambient Occlusion** switches it on (the
default) or off (the studio light, with the cast shadows unless View → Lamp Shadows is off). It is kept between launches, and greyed out while ray
tracing is on (ray tracing finds the same darkening, and more, itself).

```
swift run Lepine --render frame.png --ray-tracing off                          # with ambient occlusion
swift run Lepine --render frame.png --ray-tracing off --ambient-occlusion off  # without it (add --lamp-shadows off for the plain studio light)
```

`--ambient-occlusion` takes `on` or `off`, and only with `--ray-tracing off`. Like
`--ray-tracing window`, `--ray-tracing off` renders 60 frames as the window would and prints the
GPU time per frame, leaving out the first 4.

## How it works

The technique is McGuire, Mara and Luebke's "Scalable Ambient Obscurance" (HPG 2012), done at
half size because occlusion changes slowly across the image. Each frame, `Lighting.studioWithOcclusion`
runs four passes (`ScreenSpaceOcclusion`, `AmbientOcclusion.metal`):

1. **Distances** (`meshDistanceFragment`): the scene drawn at half the target's size, each
   pixel storing its distance from the camera (32-bit float; 0 where nothing is).
2. **Estimate** (`estimateOcclusion`): from each pixel's distance, the point it shows is rebuilt
   in the world, and its normal from the neighbors on the side whose distance is closer to its own
   (so a pixel at a part's outline takes its slope from its own part). Eleven samples on a spiral
   of 2 mm radius around it (in pixels, as far as 2 mm reaches at that distance, at most 48)
   each count by how far they rise above the point's tangent plane, fading to nothing at 2 mm.
   The spiral is turned differently in each pixel of a 4 × 4 block (a Bayer ordering).
3. **Blur** (`blurOcclusion`, twice: across, then down): a Gaussian over 9 samples that only takes
   samples within 2% of the pixel's distance, so a wheel's occlusion doesn't spill onto the plate
   behind it. It is wider than the 4 × 4 block, so it averages the 16 spiral turns into a smooth
   result.
4. **Lighting** (`meshOccludedFragment`, or `meshOccludedMotionFragment` when antialiased over
   time or with depth of field on, which also writes motion vectors and depths): the usual studio-lit pass at full size
   (`StudioLight.h`, shared with the plain one), reading the occlusion from the four nearest
   half-size samples, weighted by nearness and by how close their distance is to the pixel's own.
   Diffuse light is multiplied by the occlusion (with View → Lamp Shadows on, only the rest of
   the studio's light: the softbox's and lamps' shares have their own shadows); reflections by Lagarde and de Rousiers's
   "specular occlusion" (Moving Frostbite to PBR, 2014), which keeps more of a polished
   surface's reflection when seen square on. Nearly every part is metal, so this is what shows.

## Files

- `Sources/Renderer/ScreenSpaceOcclusion.swift`, `AmbientOcclusion.metal`, `StudioLight.h`;
  changes in `Lighting.swift`, `FrameRenderer.swift`, `Shaders.metal`
- `Sources/LepineApp/RenderCommand.swift` (`--ambient-occlusion`, the timing for
  `--ray-tracing off`), `LepineApp.swift` (View → Ambient Occlusion)
- `Tests/RendererTests/AmbientOcclusionTests.swift`; `Tests/AppTests/ReferenceImageTests.swift`
  (`back-ring-occlusion`), `RenderCommandTests.swift`; `scripts/render-references.sh`,
  `scripts/gpu-tests.txt`

## How it was checked

- `AmbientOcclusionTests` (a floor seen straight down from 10 mm):
  - `aLoneFloorKeepsTheStudioLight`: a matte and a polished floor alone, with and without
    occlusion, differ by at most 2 levels per channel. It caught a real fault while being written:
    at the image's left and top edges the normal fell back to facing the camera, and the floor
    there shaded itself.
  - `theFloorBesideAWallGoesDarkAndOpenFacesDoNot`: beside a block 1 mm high, the floor goes
    11% darker with occlusion and 14% ray-traced (the test asks for at least half of ray
    tracing's darkening); the floor 8 mm away and the block's top stay within 1% (measured
    unchanged).
- `ReferenceImageTests`: `back-ring-occlusion`, the back with ambient occlusion (and cast
  shadows since step 13b-1, re-approved by the owner, 2026-12-07; again at the shadows' 0.4
  strength, re-approved 2026-12-07).
- `RenderCommandTests.ambientOcclusionCanBeTurnedOffWithoutRayTracing`.
- Faults planted one at a time, each failing the wall test: the occlusion never applied; the blur
  and the upsampling ignoring distance, so occlusion bleeds across edges (one-off, step 7b-3).
- The back at 2560 × 1600 against the ray-traced still, the escapement cropped, looked at for
  radii 0.8 to 3 mm and strengths 1 to 5; the back, the dial side and the train with the frame off
  looked at with the chosen settings (one-off, step 7b-3).
- Longer reach, against the ray-traced still (one-off, 2026-12-05): 4 mm (cap 96 pixels) and
  5 mm (cap 128), strength 3, on the back's escapement crop and the dial side zoomed in (35 mm
  away, tilted 25°) towards the ring's inner edge. Neither gave the soft shadow the ring throws on
  the plate ray-traced (that shadow has a direction, which ambient occlusion lacks). Both added grey
  streaks on the dial ring under the minute hand, mottled the plate under the balance and faded the
  jewel sinks' rims. GPU time at 4080 × 2422: 2.2–2.5 ms at 2 mm, 2.4–2.6 ms at 4 mm, 2.7–2.9 ms
  at 5 mm.
- GPU time per frame, `--render` on an M4 Max with nothing else using the GPU (one-off, step 7b-3):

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
- No reflections of other parts. With View → Lamp Shadows off, the lamps' and the softbox's light
  is darkened, not shadowed: there is no direction to the shade. With it on (the default), it
  darkens only the rest of the studio's light, and the lights cast shadows
  ([Cast shadows](cast-shadows.md)).
- Up close the 2 mm radius covers more than 48 half-size pixels, and then it reaches less than
  2 mm.
- A part thinner than a half-size pixel (a hairspring coil, seen from afar) isn't in the
  distances image and gets no occlusion.
- Polished parts in deep gaps stay lighter than ray-traced: their darkening there comes from
  reflecting other parts, which this can't do.
- With antialiasing in the window, the distances are drawn with the jittered camera but read
  back as if at the pixels' centers: a small error that changes each frame and that the
  antialiasing averages ([Antialiasing](antialiasing.md)).

## Decisions

- **A non-ray-traced picture that looks as good as possible** (owner, 2026-12-05): ray tracing in
  the window ran the fans. Ray tracing stays the window's default, decided after seeing this
  and the timings (owner, 2026-12-06).
- **Screen-space ambient occlusion, not shadows baked once at start-up** (step 7b-3): the plates
  and bridges have too few vertices to hold baked shading, and moving parts would need it
  recomputed. SAO is the standard, cheap way.
- **Half size, from distances only** (step 7b-3): with full-size layers it cost 1.2 ms more a
  frame at 4080 × 2422, against 0.7 ms at half size, for the same look.
- **A 4 × 4 interleaved spiral turn, not SAO's per-pixel hash** (step 7b-3): the hash left blotches
  on the plate under the balance at strengths above 1.5.
- **2 mm, strength 3** (step 7b-3): chosen by eye and set so the floor beside a wall darkens about
  as much as ray-traced (11% against 14%). Kept after trying 4 and 5 mm (owner, 2026-12-05): a
  longer reach smudged the dial ring and plates, cost more, and didn't give the dial ring's shadow;
  real cast shadows are parked in [ideas.md](../ideas.md).
- **View → Ambient Occlusion, on by default, off for the plain studio light** (step 7b-3): a
  debugging aid to compare, like View → Denoiser's None.

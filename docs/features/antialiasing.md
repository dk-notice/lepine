# Antialiasing

## What it does

Smooths the edges of thin teeth, hairspring coils, hands and printing, which otherwise show as
stair steps, and calms the sparkle of curved polished steel, in the window and in `--render`
(in the window MetalFX smooths edges its own way, and Denoiser → None is left raw).

| Without antialiasing | With |
|---|---|
| ![Minute hand and numerals, jagged](../images/antialiasing-off.png) | ![The same, smooth](../images/antialiasing-on.png) |

## How to use it

On by default. **View → Antialiasing** turns it off in the window, for comparison; it is kept
between launches. With View → Show Statistics on, the lighting line includes ", antialiased" while
it runs (before the aperture when depth of field is on).

```
swift run Lepine --render frame.png                       # ray-traced still, supersampled
swift run Lepine --render frame.png --antialiasing off    # jagged, for comparison
swift run Lepine --render frame.png --ray-tracing window  # window frames, antialiased over time
swift run Lepine --render frame.png --ray-tracing off     # likewise: window frames without ray tracing
```

`--render` draws a ray-traced still; without ray tracing it renders a run of window frames
(as it always has, to time them), so those are antialiased over time. A supersampled still
without ray tracing is what `renderOffscreen` gives with no `FrameHistory`, as the tests use.

## How it works

Three parts, in `Antialiasing.metal` and the shading headers.

- **Stills are supersampled** (`Supersampling`, `addStillSample`). The scene is drawn again for
  each of 16 points inside the pixel (the camera shifted by a fraction of a pixel, the Halton
  sequence in bases 2 and 3), and the 16 pictures averaged in linear light, uncovered samples
  counting as the background's light. A ray-traced still shares its paths out over the points, as
  evenly as the count allows (at the default 256 samples, 16 at each point; fewer than 16
  samples use the first that many points), the surfaces drawn again before each point's batches
  (`RayTracedLighting.encode`), so stills of both lightings use the same points.
  A still of one sample is drawn at the pixel's center.
- **Window frames are antialiased over time** (`TemporalAntialiasing`, `resolveAntialiasing`). Each
  frame the camera is shifted to the next point of the same sequence (`FrameHistory.jitter`), and
  the frame is blended, at a tenth, into the picture so far, read from where each point was last
  frame through the motion vectors (in pixels; the ray-traced surface pass already wrote them for
  the denoisers, and the studio-lit passes now write them too, `Motion.h`). Before blending, the
  history is clipped into a box around this frame's 3 × 3 neighbors' colors (their mean ± one
  standard deviation, kept within their smallest and largest, in luma and color differences), so where a part has moved away, the old
  picture can't trail behind it. Light is divided by 1 + its brightest channel before blending and
  multiplied back after, so a lamp's highlight doesn't outweigh its neighbors at an edge. A pixel
  follows the motion of its nearest neighbor (by depth), so an outline moves with its part. The
  history is read with a Catmull-Rom filter, which keeps the picture from softening as the camera
  turns. The method is Karis's ("High Quality Temporal Supersampling", SIGGRAPH 2014), with
  Salvi's variance clipping (GDC 2016), Pedersen's clip towards the box's center (INSIDE, GDC
  2016) and Jimenez's five-tap Catmull-Rom ("Filmic SMAA", SIGGRAPH 2016). It runs after the
  accumulation when ray-traced; MetalFX smooths edges itself, and Denoiser → None stays raw (a
  debugging aid for seeing the grain), so neither is antialiased here. The result carries the
  background in its edges, so the tone-mapping pass draws it whole (`carriesBackground`).
- **Geometric specular antialiasing** (`filteredRoughness` in `MeshShading.h`). Where the normal
  turns quickly across a pixel (a pinion's flank, a screw head's rim), the pixel covers many
  reflection directions, and one bright one makes it sparkle as the part moves. The roughness is
  widened by the normal's spread over the pixel (its screen derivatives): Kaplanyan, Hill, Patney
  and Lefohn (HPG 2016) and Tokuyoshi and Kaplanyan (2019), in Filament's form with its defaults
  (variance 0.15, threshold 0.2). Flat faces keep their roughness exactly. The ray-traced surface
  pass stores the widened roughness, which the tracing reads, so both lightings agree.

## Files

- `Sources/Renderer/Antialiasing.metal`, `TemporalAntialiasing.swift`, `Supersampling.swift`,
  `Motion.h`; changes in `FrameRenderer.swift` (`renderFrame`'s `antialiasing`),
  `FrameHistory.swift`, `RayTracedLighting.swift`, `RayTracing.metal`, `Shaders.metal`,
  `AmbientOcclusion.metal`, `ScreenSpaceOcclusion.swift`, `MeshShading.h`, `StudioLight.h`,
  `OffscreenImage.swift`
- `Sources/LepineApp/LepineApp.swift` (View → Antialiasing), `MovementView.swift`,
  `RenderCommand.swift` (`--antialiasing`, `RenderCommand.render`), `StatisticsOverlay.swift`
- `Tests/RendererTests/AntialiasingTests.swift`, `LiveRayTracingTests.swift`;
  `Tests/AppTests/RenderCommandTests.swift`, `ReferenceImageTests.swift`

## How it was checked

- `AntialiasingTests`: a gray slab turned 20° against the background, seen from straight above.
  The truth is the same scene drawn at 4 × the size without antialiasing, each 4 × 4 block
  averaged in linear light; errors are the mean difference over the edge pixels, in levels of
  255.
  - `aStillsEdgesComeCloseToTheTruth`, `aRayTracedStillsEdgesComeCloseToTheTruth`: under a quarter
    of the jagged still's error (measured 5.9 against 33.9, both lightings).
  - `windowFramesSmoothTheEdges` (studio, ambient occlusion, ray-traced with accumulation): after
    32 window frames, under 0.4 of the jagged error (measured 7.7 to 7.8).
  - `aMovingSlabLeavesNoTrail` (studio, ray-traced with accumulation): the slab sliding 1.5 pixels
    a frame; the edge under 0.6 of the jagged error (measured 10.0 against 33.9), and pixels more
    than 2 pixels behind it within 2 levels of the background (measured 0).
  - `curvedPolishedPartsMatchTheStudio`: a polished steel cylinder, ray-traced and studio-lit,
    within 2 levels (measured 1).
  - `stillPointsCoverThePixel`.
- `RenderCommandTests.antialiasingIsOnUnlessTurnedOff`; `LiveRayTracingTests.historyStartsAgainAfterAChange`
  (switching antialiasing starts the history again).
- `ReferenceImageTests`: all seven images were re-made with antialiasing and approved by the
  owner (2026-12-06). The test now renders through `RenderCommand.render`, so a case without
  ray tracing is the last of a run of window frames, exactly as `--render --ray-tracing off`.
- Faults planted one at a time: the history read at the pixel itself instead of along the motion
  vector (`aMovingSlabLeavesNoTrail` failed, edge error 51); the ray-traced surface pass storing
  the unwidened roughness (`curvedPolishedPartsMatchTheStudio` failed, 146 levels) (one-off,
  step 7d-1).
- GPU time per window frame, `--ray-tracing window` and `--ray-tracing off` at 10:08:30 on an
  M4 Max, antialiasing off → on: ray-traced 2.87 → 3.31 ms at 2560 × 1600 and 5.96 → 6.85 ms at
  4080 × 2422; ambient occlusion 0.99 → 1.22 ms and 2.52 → 3.30 ms (one-off, step 7d-1).
- The running window at 4080 × 2422, ray-traced with accumulation, captured: smooth edges, the
  statistics reading 120 fps, GPU 6.9 ms, slowest 7.6 ms; with Metal API validation on, the app
  and `AntialiasingTests` printed only the validation banner (one-off, step 7d-1).

## Not checked

- How motion looks in the running window (orbiting, the balance swinging): by eye only, by hand.
- The View → Antialiasing menu item itself: tried by hand.
- Whether the finishes' shimmer when zoomed far out is gone: temporal antialiasing averages it,
  but it was not compared by eye.

## Known limits

- A moving edge softens over about a pixel: the history is read between pixels every frame. A
  frame right after a change (of size, lighting, the lighting's effects, antialiasing or the items shown) starts afresh and
  shows jagged edges for a few frames.
- The breathing hairspring changes shape between frames without motion vectors for it, so its
  coils rely on the clip and can look softer while it moves.
- With ambient occlusion, the half-size distances are drawn with the shifted camera but read back
  as if at the pixels' centers: a small error that changes each frame (or each pass of a
  supersampled still), averaged by the antialiasing.
- A supersampled still without ray tracing draws the scene 16 times.

## Decisions

- **Temporal antialiasing in the window, supersampling in stills** (step 7d-1): the window can't
  afford 16 passes a frame; a still can. MSAA was not used: the ray-traced picture is shaded from
  a G-buffer, which MSAA doesn't fit.
- **Jitter for the antialiasing as well as MetalFX** (step 7d-1, replacing "jitter only for
  MetalFX" of 7b-2): the resolve is what turns the moving samples into smooth edges.
- **Not after MetalFX or None** (step 7d-1): MetalFX smooths edges itself; None is kept raw to
  show the grain.
- **A tenth of each frame, a one-deviation box** (step 7d-1): the usual values (Karis 0.05 to
  0.1, Salvi 1 to 1.25), the sharper end of each; not tuned on the running window.
- **The same 16 points for both lightings' stills** (step 7d-1): edges then agree, which the
  "ray tracing matches the studio" tests rely on.

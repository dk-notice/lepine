# Ray tracing

## What it does

Lepine traces the studio's light through the movement with the GPU's hardware ray tracing, so
parts reflect each other and shadow the studio. Steel pinions and arbors mirror the gilt wheels
around them, a wheel shows the wheel below it through its crossings, the glossy dial picks up a
soft reflection of the hands, and gaps, overhangs and meshing teeth go dark. Where nothing is in
the way, a surface looks exactly as it does with the studio light alone
([Materials and lighting](materials-and-lighting.md)). The studio's two bright lamps cast
shadows of their own (step 13a): under the balance cock's arm and along the balance rim the
shadow falls away from the lamp, sharper than the rest of the studio's soft shadows.

Both the window and `--render` ray-trace. A still averages 256 random paths a pixel. The window
traces as many paths a pixel each frame as the GPU has time for at the chosen frame rate, up to
16 (step 12b; or one, by Performance → Ray Tracing Paths), at full resolution, and cleans up the grain
from earlier frames: by **temporal accumulation** (the default), by **MetalFX's denoiser**, or not at all.
With accumulation, parts that stand still under a still camera keep sharpening (step 14b-2):
about a second after the last drag, the plates, bridges and the shadows between still parts
average up to 1,024 frames and settle close to a still's look; with Time → Paused the whole
movement does.

![The back at 10:08:30, ray-traced](../images/ray-tracing-back.png)
![The train with the frame off, ray-traced](../images/ray-tracing-train.png)

## How to use it

In the window: **Lighting → Ray Tracing** picks Shadows and Reflections (the default), Shadows
(parts a reflection meets darken it but aren't seen in it, so polished parts show black where
they mirrored their neighbors: a look to compare, it saves little time) or Off (the studio light
with ambient occlusion unless Lighting → Ambient Occlusion is off, which costs much less GPU time:
[Ambient occlusion](ambient-occlusion.md)). **Lighting → Lamp Shadows** (on by default) aims shadow
rays at the studio's two bright lamps; off, their shadows are soft and point nowhere, as before
step 13a, and a full-screen frame takes about 2 ms less on an M4 Max. **Lighting → Denoiser** picks how the grain is cleaned up: Accumulation
(the default), MetalFX or None. **Performance → Ray Tracing Paths** picks how many paths a pixel each
frame traces: Fill the GPU (the default) adds paths while the GPU has time to spare, so a lower
frame rate or a smaller window gives a less grainy picture; One a Frame keeps one, for less
power. **Performance → Resolution Scaling** traces a smaller picture for MetalFX to enlarge, by default
only when the frame rate falls well short ([Resolution scaling](resolution-scaling.md)). All are
kept between launches; Denoiser, Ray Tracing Paths and Resolution Scaling are greyed out while ray
tracing is off. Lamp Shadows also works with ray tracing off, by shadow maps of the lamps and
the softbox ([Cast shadows](cast-shadows.md)). View → Show Statistics shows the paths each frame traces.

```
swift run Lepine --render frame.png                       # ray-traced, 256 samples a pixel
swift run Lepine --render frame.png --samples 1024        # cleaner, slower
swift run Lepine --render frame.png --ray-tracing off     # no ray tracing: ambient occlusion
swift run Lepine --render frame.png --reflections off     # shadows alone (Lighting → Ray Tracing → Shadows)
swift run Lepine --render frame.png --lamp-shadows off    # no shadow rays aimed at the lamps
swift run Lepine --render frame.png --ray-tracing window  # as the window draws it
swift run Lepine --render frame.png --ray-tracing window --denoiser metalFX   # or none
```

`--samples` takes a whole number from 1 to 16384 and is ignored with `--ray-tracing off` or
`window`. `--ray-tracing window` renders 60 frames, 1/120 s of watch time apart and ending at
`--time`, through one frame history, writes the last and prints the GPU time per frame, leaving
out the first 4 frames (they build the acceleration structures), a debugging aid for the frame
rate:

```
GPU time per frame: 2.14 ms mean, 2.22 ms slowest, over 56 frames
```

`--denoiser` takes `accumulation` (the default), `metalFX` or `none`, and only with
`--ray-tracing window`. `--reflections` and `--lamp-shadows` take `on` (the default) or `off`;
`--reflections` not with `--ray-tracing off`, `--lamp-shadows` there switching the shadow maps
([Cast shadows](cast-shadows.md)).

## How it works

- **Lighting choice** (`Lighting`, Renderer): `.studio` (step 7a), `.studioWithOcclusion`
  (step 7b-3, [Ambient occlusion](ambient-occlusion.md)), `.rayTraced(samplesPerPixel:)` for stills, or `.live(LiveDenoiser)` for window frames, passed to `FrameRenderer.renderFrame`
  and `renderOffscreen`. A ray-traced scene with no parts is drawn with `.studio` (there is
  nothing to trace).
- **Acceleration structures** (`SceneAccelerationStructures`): what the ray-tracing hardware
  searches. One per uploaded mesh (its triangles in its own frame), built once on the first
  ray-traced frame, and one per frame placing the meshes drawn in that frame by their
  transforms (instances); the per-frame one holds only a few hundred boxes, so it is rebuilt each
  frame. A buffer of each mesh's vertex and index buffers by GPU address lets the shader read a
  hit triangle's normals; `InstanceData` gives each instance's transform and material.
- **Surface pass** (`RayTracedLighting`, `surfaceVertex` and `gBufferFragment` in
  `RayTracing.metal`): the scene is rasterized as usual, but each pixel stores its surface
  instead of its light: position (32-bit floats), normal, reflectance at normal incidence (f0)
  and diffuse color (half floats); the normal's and f0's fourth channels hold a machined finish's
  groove angle and anisotropy ([Finishes](finishes.md)), the diffuse color's the oxide film's
  thickness on blued steel ([Blued steel](blued-steel.md)) or, on a clear part, its absorption
  and a negative marker ([Ruby jewels](ruby.md)), and the tracer reads roughness from the
  roughness image below. This is a "G-buffer". It also
  stores, for window frames' denoisers (stills write them too, unused): the **motion vector**
  (how far, in pixels, back to where the point was last frame, from each part's transform last
  frame and the camera's), the view depth
  now and where the point was last frame, roughness alone, and the split-sum weight of the
  reflection ("specular albedo").
- **Tracing** (`traceStudioLight`, a compute kernel): from each pixel's surface it follows random
  paths and averages them:
  - *Reflection:* one ray per path, drawn from the surface's GGX lobe (the spread of
    directions a surface of that roughness reflects into, Filament's model; stretched across the
    grooves on a finished face, [Finishes](finishes.md)). If it leaves the movement,
    the blurred studio is read along the mirror direction (bent across a finish's grooves)
    exactly as step 7a does (noise-free);
    if it hits a part, that part is lit the same way, one bounce further, and a path still inside
    the movement after two reflection rays (three through a ruby, [Ruby jewels](ruby.md)) counts
    as dark. A part seen in a rough reflection is
    treated as at least as rough as the surface showing it (path regularization, Kaplanyan and
    Dachsbacher 2013), which keeps polished neighbors mirroring a lamp from speckling a rough plate.
  - *Diffuse* (non-metals: dial, printing), on the visible surface and on a hit part: the
    step 7a light, less the studio light (blurred to roughness 0.6) along one cosine-weighted ray
    if that ray is blocked. The open part of the estimate is exact, so open faces carry no noise.
  - *The lamps' shadows* (step 13a, on the visible surface, not on a clear part): the studio
    is split into its two bright lamps and the rest (`StudioLamps`: each pixel over 50 times
    the studio's mean gives the lamps its light above that level; the rest is capped there, so
    it stays smooth). A blocked reflection ray takes away only the rest, read from
    `prefiltered − lampPrefiltered` (the lamps blurred by the same prefiltering); a blocked
    diffuse ray takes away the rest and its share of the lamps, weighed against the aimed ray. The lamps'
    blocked share is found by rays aimed at them: one ray to a lamp pixel picked in proportion
    to its power (a binary search of a running sum), shared by the diffuse and reflected light,
    and for the reflection one more drawn from the lobe the studio was blurred with (round the
    mirror direction, seen head-on), traced only if it meets a lamp, plus a ray along the mirror
    direction for the unblurred share of a polished surface. The two are combined by multiple
    importance sampling (Veach and Guibas 1995, balance heuristic), and weighed by the same
    blend of the two stored blur levels the studio is read between, so where every ray is
    blocked the lamps' share taken away averages to their blurred light and a closed gap stays
    dark. A metal surface whose blurred reflection holds under 10% of lamp light works the
    lamps out only now and then, in proportion, counted for more when it does (Russian
    roulette), and under 0.1% not at all: most of the plates then cost no extra ray. The aimed
    ray takes Halton points (bases 2 and 3), not R2, so it isn't tied to the reflection ray's.
  - *Clear parts* (rubies): a path goes into the part, bent, absorbed and reflected inside, and
    on to what lies beyond, and the part glows red by fluorescence ([Ruby jewels](ruby.md)).
    Shadow rays skip clear parts (instance masks).
  - *Bad paths* (step 12-3): a path that comes out infinite or not-a-number, or would trace a
    ray whose origin or direction isn't finite or whose direction has no length (what Metal's
    intersector does with one is undefined), is dropped: the noise-free studio-only light takes
    its place, and an atomic counter adds it up (`FrameTiming.badPaths`, read by the control
    channel's `stats` and `frames`). Shaders are compiled with fast math, under which the compiler
    may drop `isnan` and `isinf`, so `Finite.h` tests the float's exponent bits instead. On the
    whole movement none is dropped (`BadPathTests`); before step 12-3 a rounding fault in the GGX
    sampling dropped about one path in 370,000, which reached the window as green patches.
  - Samples: the first two dimensions of each path from the R2 sequence (Roberts, 2018), shifted per
    pixel, worked out in 32-bit fixed point so the points stay spread however far a window's
    path numbers run (in floats they fell onto a grid past 2^20 paths and stood still past
    2^24, about 10 hours at 8 paths and 60 fps; found in the v1.1 code review); the rest from a hash (PCG, a fast integer scrambler). The same pixel and sample number
    always give the same ray, so a render repeats exactly; window frames add the paths traced by
    earlier frames to the sample number (`FrameHistory.nextSequenceOffset`), so each frame traces
    new rays even when the count changes from frame to frame (step 12b; before, the frame count
    times this frame's paths, which repeats earlier rays when the count changes).
  - A still's paths are added up in a 32-bit float image, 16 samples a pixel per command buffer,
    so a long still doesn't trip macOS's GPU watchdog. Each is committed as soon as the next is
    made: a command queue holds at most 64 uncommitted or unfinished ones, so a still of more than
    64 batches (1024 samples) would otherwise wait forever for a free one. A supersampled still
    draws the surfaces again at each of its 16 points; the command buffer that does so is
    committed only once the last batch has finished on the GPU (the CPU waits for it: Decisions).
    A window frame's paths
    (one batch, at most 16) go into a half
    float image, and the kernel also writes the visible surface's studio-only light (the step 7a
    light, which every path gives where nothing is in the way; on a clear part, its reflection
    alone) when the accumulation will use it.
- **Temporal accumulation** (`Accumulation.metal`, `TemporalAccumulation`, one per window): each
  pixel keeps a running mean, over up to 32 frames (1,024 where nothing can change: below), of its *difference* from the studio-only
  light, and adds it back to this frame's exact studio-only light. On open faces the difference
  is zero, so they stay as sharp and quick as the step 7a picture, lamp highlights included; only
  shadows and reflections of other parts are averaged. Each frame the mean is read from where the
  point was last frame (the motion vector, read between the four nearest history pixels), using
  only history pixels whose stored view depth is within 0.2% of the depth the point had then; where
  none is (a part has just moved out of the way), the pixel starts again. In a pixel's first four
  frames of history, in place of its own single sample it takes the mean difference of its neighbors on the same surface (depth within
  1%, normals within about 25°) within 3 pixels for its first two frames and 1 pixel for the next
  two (the disocclusion blur of SVGF, Schied et al. 2017): behind the swinging balance a band of
  plate is uncovered every frame. Background pixels are left to the tone-mapping pass. A value
  that isn't finite never enters the mean (step 12-3): a bad sample counts as no sample, a bad
  history pixel as no history, a neighbor with a bad value is left out of the blur, and a history
  tap of weight 0 isn't read at all (0 × not-a-number is not-a-number). The antialiasing and
  depth of field take a whole pixel that isn't finite as dark.
- **Long averaging** (step 14b-2): a pixel's mean may run up to 1,024 frames
  (`TemporalAccumulation.longFrames`) once its light can't have changed for 128 frames
  (`settleFrames`; by then the 32-frame mean keeps (31/32)^128, 2%, of what was there before).
  Its light can change when the camera moves, a material changes (Movement → Finishes), the
  studio turns (Lighting → Moving Light, [Moving light](moving-light.md)), or one
  of its paths crosses a moving part's space. That space is a **swept cylinder**
  (`SweptCylinder`): for each item whose transform or mesh changed since last frame, the
  cylinder round its own Z axis that holds its mesh (`GPUMesh.axialRadius`, `axialHeights`),
  merged for items on one axis. The tracer tests every ray it traces against them: shadow rays
  to infinity (a part may move into their way), others up to what they hit, and the visible
  point itself; a pixel whose paths cross one gets alpha 0 in the studio-only light it writes.
  The accumulation keeps each pixel's age (frames since its light could last have changed, up to
  255, in an 8-bit image beside the depth), read from the history like the mean (the least of
  the taps used), and sets it to 0 on such a frame. The means are 32-bit floats: past a few
  hundred frames a half float's mean no longer moves by a frame's 1/n share.
- **MetalFX** (`TemporalDenoiser`, one per window): Apple's `MTLFXTemporalDenoisedScaler` at
  full resolution (input and output the same size), fed the frame, its depth, motion vectors,
  normals, roughness and diffuse and specular albedo. The camera is jittered by a sub-pixel
  Halton offset each frame (bases 2 and 3, 32 frames a cycle), so MetalFX also smooths edges.
  Its output has no "nothing here" marker, so the background is written into the frame as the
  light that tone-maps exactly to the background color (`FrameRenderer.backgroundLight`). Making
  a denoiser takes 120 to 340 ms, so after a resize a new one is made only once the size has
  held for 15 frames; until then frames show undenoised.
- **Frame history** (`FrameHistory`, one per window): last frame's camera and each part's
  transform (matched by their place in the scene's list), the item identities
  (`DrawItem.identity`), the frame count, and the window's accumulation, MetalFX denoiser and
  antialiasing. A frame lit another way, a change of size, of the parts drawn or their order
  (the identities), of denoiser or of antialiasing starts the history again, and a still drawn
  with it makes it forget. The hairspring keeps one identity while it swaps shapes.
- **Antialiasing** ([Antialiasing](antialiasing.md)): a still draws each point's batch of paths
  with the surfaces shifted to that point in the pixel; window frames with accumulation are
  antialiased over time after it.
- **Shared rules:** `MeshShading.h` holds the vertex layout, the uniforms and Filament's material
  rules used by both `Shaders.metal` and `RayTracing.metal`, so the two lightings agree.
- **Swift and shader twins:** seven `.metal` files (Accumulation, AmbientOcclusion,
  Antialiasing, Environment, RayTracing, Shaders, ShadowMaps) each have a `layoutOf…` kernel
  (`LayoutCheck.h`) writing the sizes and field offsets of the structs Swift fills in that the
  file defines or includes, and the constants it copies from Swift, into a buffer; `LayoutCheckTests` compares them with Swift's `MemoryLayout`
  (step 12-1). The kernels are never used to draw.
- **Winding:** meshes are wound counterclockwise seen from outside, which is what the rasterizer
  calls front-facing; Metal's intersector calls the same faces clockwise (its default). Rays cull
  back faces, so a ray leaving a surface never stops inside a part (except inside a clear part,
  where they cull none: [Ruby jewels](ruby.md)).

## Files

- `Sources/Renderer/Lighting.swift` (with `LightingEffects`), `StudioLamps.swift`, `StudioEnvironment.swift`
  (the lamp images and list), `RayTracedLighting.swift`, `SceneAccelerationStructures.swift`,
  `FrameHistory.swift`, `TemporalAccumulation.swift`, `SweptCylinder.swift`, `TemporalDenoiser.swift`,
  `RayTracing.metal`, `Accumulation.metal`, `Finite.h`, `MeshShading.h`, `Motion.h`; changes in `FrameRenderer.swift`,
  `OffscreenImage.swift`, `Shaders.metal`, `GPUMesh.swift`
- `Sources/LepineApp/RenderCommand.swift` (`--ray-tracing`, `--samples`, `--denoiser`,
  `--reflections`, `--lamp-shadows`), `LepineApp.swift` (Lighting → Ray Tracing, Lamp Shadows,
  Denoiser, Ray Tracing Paths),
  `MovementView.swift`, `PathBudget.swift` (step 12b; how it decides:
  [performance.md](performance.md), "How Fill the GPU decides")
- `Sources/Renderer/LayoutCheck.h` and the `layoutOf…` kernels at the end of seven `.metal` files
- `Tests/RendererTests/RayTracingTests.swift`, `LampShadowTests.swift`, `LiveRayTracingTests.swift`, `RepeatedRenderTests.swift`, `LayoutCheckTests.swift`,
  `FrameHistoryTests.swift`, `AccumulationTests.swift`;
  `Tests/AppTests/ReferenceImageTests.swift`, `RenderCommandTests.swift`, `BadPathTests.swift`,
  `MovementSceneTests.swift`

## How it was checked

- `RayTracingTests` (scenes of a floor seen straight down, other parts out of view, 64 samples):
  - `rayTracedLightMatchesTheStudioWhereNothingIsInTheWay`: a matte and a polished floor alone,
    a blued steel floor, a plain steel floor at the screws' roughness (0.15, where a lamp's edge
    lies in the blurred reflection: 3 levels apart in step 7c-2, 2 when re-measured on 2026-12-06) and three
    floors with machined finishes, ray-traced and studio-lit, differ by at most 2 levels per
    channel; `finishedFloorsMatchTheStudioFromAnAngle` checks the
    finished and blued floors from 45° too ([Finishes](finishes.md),
    [Blued steel](blued-steel.md)).
  - `aRoofShadowsTheFloorBeneathIt`: under a roof 3 mm up, the floor keeps under 60% of the
    open side's share of its studio-lit light (measured: 33% against 82%).
  - `aPolishedFloorReflectsAPartBesideIt`: a red block beyond the view shows in a mirror floor
    (red over blue 2.5, against 1.0 studio-lit; the test asks for 1.5 times).
  - `anEmptySceneRayTracedIsAllBackground`: a fresh renderer with no meshes.
  - `aStillOfMoreThan64BatchesFinishes`: a 16 × 12 floor still at 2000 samples (128 command
    buffers: 16 points × 8 batches) finishes within a minute; it runs on its own thread so a hang fails the test instead
    of stopping the run.
- `LampShadowTests` (step 13a): the lamps are 1,232 pixels holding 8.9% of the studio's light,
  every one over the threshold, with a running sum rising to 1; a 0.6 mm post on a matte floor:
  the spot where the brightest lamp's shadow falls is 10.1 levels darker than its mirror spot on
  the lamp's side with lamp shadows, 2.5 lighter without (the test asks for 3 darker than
  without); a closed gap (the camera between the floor and a roof 0.6 mm up): no lighter with
  them, and on metal within 2 levels (measured: matte 52.7 against 60.5, mirror and gilt within
  1); Shadows shows no red from a red block a mirror floor reflects.
- Faults planted one at a time (one-off, step 13a): the lamps ignored (`lampCount` 0) failed the
  post test; the lamps' share weighed by the exact roughness's lobe rather than the stored
  levels' blend failed the closed gap on the mirror floor (46.5 against 40.4).
- Before lamp sampling, two simpler ways were tried and dropped (one-off, step 13a): taking
  away, for each blocked reflection ray, the studio along that ray blurred to its share of the
  lobe (filtered importance sampling): drawn from the surface's true lobe it left light in
  closed gaps; drawn from the blurred studio's lobe it made the window's grain after 32 frames
  3 to 4 times today's (12–21 levels from a clean still against 3–5) and left black and blue
  speckles even at 1024 samples; blurred more, metal shadows came out too dark, with blue
  patches.
- Lamp threshold (one-off, step 13a): at 10, 20 and 50 times the mean, window grain after 32
  frames in four floor-under-roof scenes was 6.6–12.7, 3.8–7.5 and 3.3–6.3 levels from a
  1024-sample still, against 3.0–4.8 before; the back at 1024 samples showed the lamps'
  shadows at 20 and 50 alike.
- The back and dial side at 10:08:30, before and after, at 256 and 1024 samples, looked at side
  by side: shadows under the balance cock and rim fall away from the lamp, nothing else changes;
  the `back-ring` reference image changed in 547 pixels (0.21%), all in shadows, and was
  re-approved (owner, 2026-12-07); the other six cases still match (one-off, step 13a).
- The window full screen (4112 × 2580) with lamp shadows on: at 120 fps one path was dropped in
  1,642 frames, before the last guards (a lamp straight opposite the mirror direction, a sample
  counted up to a million times); after them 0 in two 60-second `frames` runs at 60 fps. The
  dropped path's cause wasn't pinned down (one-off, step 13a).
- `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime`: the floor under a roof, a
  256-sample supersampled still at 128 × 96 rendered 1000 times in one renderer: every still
  equal to the first to the byte, none failed on the GPU (about 9 s).
- With the CPU's wait before a still's surface pass taken out, that test failed in 4 of 4 runs;
  with it, it passed 6 of 6, and the same still at 1024 samples, 300 times, came out the same in
  22 of 22 runs, with one GPU failure in one of them (one-off, 2026-12-07).
- `LiveRayTracingTests` (the same kind of scenes, 32 window frames through one history):
  - `accumulatedOpenFacesMatchTheStudioFromTheFirstFrame`: a lone matte or gilt floor, first
    accumulated frame against studio-lit, within 2 levels (both without antialiasing: a
    jittered frame and a supersampled still differ at the lamps' reflected edges).
  - `shadowsComeCloseToTheManySampleStill`: the floor under a roof, against a 1024-sample still:
    mean difference under 6 levels for accumulation and MetalFX, over 50 raw (measured 3.0, 4.1
    and 71.4 in step 7d-1; with lamp shadows 3.3, 1.6 and 59.9, step 13a, and the raw bar
    lowered from 60, owner, 2026-12-07).
  - `aMovingShadowLeavesNoTrail`: floor and roof sliding together at 1.2 pixels a frame;
    accumulated against the 1024-sample still at the last position, under 6 (measured 2.5, step 7d-1).
  - `backgroundKeepsItsColor`: corners within 1 of the background color, MetalFX and
    accumulation.
  - `historyStartsAgainAfterAChange`, `metalFXWaitsForTheSizeToSettle`,
    `jitterStaysInsideThePixelAndAveragesToItsCenter`, `moreSamplesAFrameMakeLessGrain`.
  - Long averaging (step 14b-2), each over 256 frames (`longRun`; the turning test 288), against a 1024-sample still:
    `stillShadowsKeepSharpeningPastThirtyTwoFrames` (the shadowed floor under 0.75 times its
    32-frame difference; measured 0.9 against 3.3 levels);
    `aTurningPartsShadowFadesAsFastAfterLongAveraging` (a half roof out of view stands still
    while the floor settles, then turns half a turn in 32 frames: within 1 level of the same run
    with long averaging off; both about 40, the lag of a 32-frame mean); and
    `aMovingCameraKeepsTheHistoryShort`, `aChangedMaterialKeepsTheHistoryShort` and
    `aTurningLightKeepsTheHistoryShort` (the camera sliding a quarter pixel a frame, the roof's
    material changing every frame, or the studio's turn switching between 0 and 0.0001 rad each frame, step 15:
    within 0.5 of the run with long averaging off, `FrameHistory.averagesLong`).
- `MovementSceneTests.movingPartsOnlyTurnAboutTheirOwnAxes`: every item of the 6497 whose
  transform changes over 1/120 s or 0.3 s keeps its Z axis and origin, as `SweptCylinder` needs.
- Faults planted one at a time (one-off, step 14b-2): no cylinders sent to the tracer, the
  turning-roof test measured 56.0 against 39.7 and failed; camera moves ignored, the camera test
  2.77 against 1.61, failed; material changes ignored, the material test failed. A first
  camera test, a block's reflection on a polished floor with the camera circling it, came out
  the same with camera moves ignored, so it was replaced by the sliding one.
- GPU time per window frame, back view at 3456 × 2234, `--ray-tracing window`, M4 Max, three
  runs each: 7.19 ms on `main` before step 14b-2, 7.81 ms after; 7.46 with the cylinder tests
  compiled out, so about 0.27 ms for the larger history and 0.35 ms for the tests. The tests
  cost by making the tracing kernel heavier, not by running: taking turns by 8 × 8 tile (one
  frame in four) saved 0.06 ms, and a not-inlined test function on top of it made a frame
  7.94 ms; both were taken out (one-off, step 14b-2).
- The running app over the control channel (4080 × 2422, 120 fps, one path a frame), Time →
  Paused, against a 1024-path still of the same view: behind the bridges 15.4% of pixels more
  than 10 levels off 0.3 s after a camera nudge and 6.2% 9 s later (mean 3.96 → 2.21 levels);
  round the balance 9.3% → 4.6%; the bridges' faces 0.43% → 0.29%. Running at real time, the
  balance area 9 s after a nudge showed the same smear under the balance as 0.3 s after it, and
  no new trail (one-off, step 14b-2).
- 5,000 window frames at 2560 × 1600 (`RepeatedRenderTests.windowFramesDontFail`), twice with
  the scene still and twice with the roof turning every frame: 0 failed in each (one-off, step 14b-2).
- `SampleSequenceTests`: 64 consecutive points of the R2 dimensions, from path 0, 2^20, 2^24,
  2^31 and the last 64, are at least 0.05 apart round the wrapped square (always at least 0.079
  in exact R2); before the fix it failed from 2^24 on (`samplePointsForTest`, a kernel in
  `RayTracing.metal`).
- `ReferenceImageTests`: five ray-traced cases plus `back-ring-studio` (the studio light without ambient occlusion, with cast shadows) and
  `back-ring-occlusion` ([Ambient occlusion](ambient-occlusion.md)).
  The stills were unchanged by step 7b-2 (the suite passed unchanged).
- `RenderCommandTests`: `--ray-tracing`, `--samples`, `--denoiser`, `--reflections` and
  `--lamp-shadows` parsing (the last two on by default; `--reflections` refused with
  `--ray-tracing off`, `--lamp-shadows` accepted there since step 13b-1).
- Faults planted one at a time, each failing its test: the blocked light not subtracted (roof
  test); every hit treated as a miss (reflection test); the surface pass dropping a metal's color
  (match test); the intersector's winding set back to counterclockwise (reflection test)
  (one-off, step 7b-1). Motion vectors forced to zero: `aMovingShadowLeavesNoTrail` measured 14.5
  and failed (one-off, step 7b-2).
- The back at 1280 × 800, against one at 1024 samples: 64 samples differ in 235 pixels by more
  than the reference tolerance, 128 in 80, 256 in 7, 512 in none. A whole `--render` at 256
  samples took 1.85 s on an M4 Max, against 1.74 s with the plain studio light (one-off, step 7b-1).
- GPU time per window frame, `--ray-tracing window` on an M4 Max with nothing else using the GPU
  (one-off, step 7b-2):

  | Size | None | Accumulation | MetalFX |
  |---|---|---|---|
  | 1280 × 800 | 0.75 ms | — | 3.8 ms |
  | 2560 × 1600 (the default window, Retina) | 1.6 ms | 2.1 ms | 13.3 ms |
  | 3456 × 2234 (full screen, built-in display) | 3.1 ms | 3.7 ms (before the low-history blur) | 25.1 ms |

  MetalFX alone, timed with blank inputs: 11.4 ms at 2560 × 1600, 24.8 ms at 3456 × 2234; enlarging
  a half-size image 2× took 4.1 and 7.9 ms, a third-size one 3× at full screen 4.5 ms. A repeat
  with another GPU app running gave erratic times two to ten times longer.
- At 2560 × 1600 against the 256-sample still, mean difference per channel: accumulation 0.72,
  MetalFX 1.8, none 4.0 (one-off, step 7b-2). The running window (4080 × 2422) was captured in
  each denoiser mode and looked at, and the app, the window renders and the ray-tracing tests ran
  with Metal API validation on and printed only its banner (one-off, step 7b-2).
- The MetalFX jitter's sign: on a still block's edges, the reported sign, the other and no jitter
  scored alike (mean edge error 24.1, 24.8 and 23.6 levels), so it is unconfirmed (one-off,
  step 7b-2).
- `LayoutCheckTests`: every struct twin and copied constant matches. A field shifted in
  `AccumulationUniforms` and a changed finish code were each planted and failed the test
  (one-off, step 12-1).
- `FrameHistoryTests`: the history is kept for the same identities and dropped for a reordered
  or swapped list, or when reflections or lamp shadows are switched (step 13a); going back to comparing counts only was planted and failed it (one-off,
  step 12-1). In the window (4112 × 2580, ray tracing with accumulation), switching the dial off
  and on left the picture settled and smooth-edged, at 120 fps with no missed refresh (one-off,
  step 12-1).
- Step 12-1 changed no picture: 12 stills (both lightings, dial side and back, window runs with
  accumulation and none, finishes off, depth of field, no frame) rendered before and after; the
  studio-lit ones byte-identical, the ray-traced ones as close as two runs of the old code are
  to each other (ray-traced renders differ by a few pixels from run to run). Through
  `isClear`, the tracer's not-clear test in `throughClearPart` had changed about 150 ruby pixels
  by up to 94 levels, from different floating-point code alone, so it stays written out
  (one-off, step 12-1).

- `AccumulationTests`: planted not-a-number and infinite samples and history pixels stay out of
  the mean and don't spread. With the old accumulation shader every one of its six cases failed
  (one-off, step 12-3).
- `BadPathTests`: no path dropped in 240 live frames of the whole movement from five views.
  Before the GGX fix it counted 166 (back 20, dial 13, back flat 24, close on the escapement 92,
  grazing 17), and a breakdown by cause put every one at the reflection ray's half-vector on
  surfaces without a finish (one-off, step 12-3).
- GPU hangs: 90 s of live frames of a gilt floor under a matte roof at 2560 × 1600, waiting for
  each, gave 0 failed in 8,220 frames and 1 in 7,894 after the fix, so the not-a-number paths
  weren't their cause (one-off, step 12-3; `docs/bugs.md`).
- The window, full screen (4112 × 2580, ray tracing with accumulation, frame on), ran ten
  60-second `frames` checks: about 72,000 frames, `failed 0` and `bad-paths 0` in each, no green
  patch in the screenshot after (one-off, step 12-3). The last check had 608 frames not shown
  with none failed, likely the window covered or the display dimming as the run ended.
- Grain under the balance, window frames against 256-sample stills at 1600 × 1000, edges left
  out: extra paths where the history is short and history clipping were each built, measured and
  taken out again; neither looked better, and the mean held 8, 32 or 128 frames made no
  difference there (one-off, step 14b-1; numbers in `docs/ideas.md`).

## Not checked

- The Lighting → Ray Tracing and Lamp Shadows menu items themselves (step 13a): their settings were
  switched over the control channel, which writes the same keys, and the window followed; the
  menu wasn't opened.
- Smoothness in the running window, the menu switches and resizing with each denoiser: a
  screenshot can't show them, and desktop-control tools can't drive the bare executable; they are
  tried by hand.
- 120 Hz in the window itself: the times above are offscreen GPU times; the window adds the
  system's compositing; the window's own frame timing is measured in
  [performance.md](performance.md).
- How close the result is to a full path tracer: there is no reference renderer to compare with.
  Light that bounces more than twice between parts is missing, so deep gaps between polished
  parts are a little darker than in reality.

## Known limits

- Two reflection rays a path; a path still inside the movement after them counts as dark.
- Diffuse light on a part seen in a reflection is shadowed by one ray but not reflected further.
- Only the two small lamps cast aimed shadows; the large softbox is part of the rest, whose
  shadows stay soft (blocked light read from the studio blurred to roughness 0.6 for diffuse
  rays, along the mirror direction for reflections). Counting it as a lamp doubled the grain.
- The lamps' shadows are worked out on the visible surface only: a part seen in a reflection,
  or beyond a ruby, is shadowed as before step 13a.
- Lamp shadows cost about 2 ms a frame full screen on an M4 Max (offscreen 9.4 against 7.3 ms;
  [performance.md](performance.md)), so 120 fps full screen misses about 1 refresh in 8 with
  them on; and they leave a little more grain in shadows (3.3–6.3 levels after 32 frames
  against 3.0–4.8).
- Accumulation: after 32 frames a still shadow keeps some grain (3.3 levels mean against a
  1024-sample still, antialiased; 3.0 without lamp shadows), less once long averaging takes
  over (0.9 after 256 frames); near moving parts it stays at 32 frames. Shadows and reflections of a fast part (the balance) lag and leave a faint
  haze behind its rim. On the plate under the balance they smear into dark blotches: it swings
  about 44° a frame, so few pixels there keep more than a few frames of history. Step 14b-1 found
  no fix that looked better (`docs/ideas.md`). The 32 frames and the 0.2% depth tolerance are
  first guesses, not tuned.
- Long averaging counts frames, not seconds: at 30 fps it starts about 4 s after the last
  change and reaches 1,024 frames about 37 s after it. It costs about 0.6 ms a frame full screen
  on an M4 Max (above), which Performance → Ray Tracing Paths → Fill the GPU takes out of the
  paths.
- The swept cylinders hold only for parts that turn about their own Z axis; a part that slid or
  tilted could leave its cylinder, and pixels it then reached would keep a long mean of the old
  light. Every moving part of the 6497 turns (`MovementSceneTests.movingPartsOnlyTurnAboutTheirOwnAxes`).
- Paths that cross a moving part's cylinder only now and then (the hemisphere's edge) reach long
  averaging between crossings and drop back to 32 frames at the next, so they fade in a change
  as before but are noticed only as often as a path crosses.
- Rays inside a clear part (a ruby's inside reflections) aren't tested against the cylinders;
  the ray leaving it is.
- MetalFX softens the picture: edges blur over two or three pixels and lamp highlights spread
  into a ring (it clamps very bright small spots as noise). Range compression before it removed
  the ring but darkened shadows by 20 levels, so it isn't used.
- With Denoiser → None the window's edges stay jagged: it is kept raw, unantialiased
  ([Antialiasing](antialiasing.md)).
- The ray-tracing images take about 98 bytes a pixel, near 1 GB for a 4080 × 2422 window; the
  two sizes drawn most recently are kept (so two windows of different sizes don't remake them
  each frame, step 12c), up to about 2 GB. Each window adds 50 bytes a pixel for its accumulation (32 before step 14b-2: its means went to 32-bit floats and each pixel got an age), and
  MetalFX's output and its own memory; during a resize the old-size MetalFX denoiser stays until
  the new size settles.
- A window frame whose GPU work fails still counts as the last frame: the next reads unwritten
  history, which fades out over about 32 frames.
- Now and then a ray-traced frame may fail with a GPU hang, most likely when the Mac's GPU is in a
  bad state ([gpu-failures.md](gpu-failures.md), "Cause"): about one in 6,600 stills since the fix
  below, none in about 100,000 after a restart, and seen in the window before it. The window
  counts them while it measures and logs them then or while Fill the GPU chooses the paths
  (`failed` over the control channel).
- Ruby jewels are clear, with their own limits: [Ruby jewels](ruby.md).

## Decisions

- **The lamps' shadows by rays aimed at them, combined with the blurred studio's lobe**
  (owner chose lamp sampling, 2026-12-07, step 13a): cheaper ways (filtered importance
  sampling) speckled or biased (How it was checked). The lobe ray and the weights follow the
  stored blur levels, not the surface's exact roughness, or closed gaps go light or black.
- **The lamps are the pixels over 50 times the mean** (step 13a): the two small lamps; with the
  large softbox too (10 or 20) the window's grain doubled.
- **Lighting → Lamp Shadows is its own switch, on by default** (owner, 2026-12-07): about 2 ms a
  frame full screen, so 120 fps full screen doesn't hold on an M4 Max (about 104 fps). Performance →
  Resolution Scaling → Dynamic doesn't step in there (it scales only under 75% of the rate);
  50% holds 120 ([resolution-scaling.md](resolution-scaling.md)).
- **Shadows and Reflections, or Shadows** (owner, 2026-12-05 and 2026-12-07): a look choice,
  not a power one; kept as the old `rayTracing` setting plus `reflections`, so the older on/off
  setting and `set ray-tracing` stay as they were.
- **Russian roulette where the lamps hold under 10% of a metal surface's blurred reflection,
  none under 0.1%** (step 13a): it took a 2560 × 1600 frame from 4.24 to 4.10 ms (3.38 without
  lamp shadows); without a floor, a sample counted up to a million times could overflow the
  window's half floats.

- **Every frame counts alike in the accumulation, whatever its paths** (step 12b): Performance → Ray
  Tracing Paths changes the count only every second or so, and with a steady count weighting by
  paths gives the same mean (not taken, owner agreed 2026-12-07, step 14b).
- **Still pixels average up to 1,024 frames; moving parts are found by the space they sweep**
  (step 14b-2, owner agreed 2026-12-07): marking only pixels whose rays met a moving part would
  miss a shadow moving onto a still plate, so each moving part's whole turning cylinder counts.
  A moving camera or a changed material keeps every pixel at 32 frames, since reflections shift
  with the view. Testing every traced ray costs about 0.35 ms a frame full screen; a cheaper
  test of a few likely directions in the accumulation pass was offered and turned down, as it
  would miss second-order cases such as a plate reflecting a bridge that the balance shadows
  (owner, 2026-12-07: keep the exact test).
- **The smear under the balance is left as it is** (owner, 2026-12-07, step 14b-1): extra paths
  and history clipping cost GPU time and didn't look better; what was measured and what is left
  to try (A-SVGF) are in `docs/ideas.md`.
- **Stills first, the window in 7b-2** (owner, 2026-12-05): averaging many samples gives a clean
  still without a denoiser, so the look could be judged first.
- **Surface pass then a compute kernel** (a G-buffer), not rays from the shading pass: shading
  runs once per pixel, not once per overlapping triangle, and the denoisers need the same
  surface images (step 7b-1).
- **Misses read the blurred studio along the mirror direction, and diffuse light is the 7a light
  less what is blocked,** rather than sampling the studio directly: the studio's lamps are over
  500 times its average, and direct samples speckle; this way open faces have no noise and match
  step 7a exactly (step 7b-1).
- **`--ray-tracing on|off` keeps a non-ray-traced picture reachable**, as the fallback the plan
  promises, and Lighting → Ray Tracing does the same in the window (owner, 2026-12-05). Since step
  7b-3 that picture has ambient occlusion, and since step 13b-1 cast shadows;
  `--ambient-occlusion off --lamp-shadows off` keeps the plain 7a look, and the reference case
  `back-ring-studio` is it with cast shadows.
- **256 samples a pixel for stills:** within 7 pixels of a 1024-sample render at 1280 × 800, for
  0.1 s more than no ray tracing (step 7b-1).
- **The window traces every pixel, at full resolution** (owner, 2026-12-05: full resolution
  first, then decide); since step 12b with as many paths a pixel as the GPU has time for, or
  one ([performance.md](performance.md)). Tracing is cheap (3.1 ms full screen); a smaller image enlarged by MetalFX was
  measured but not built.
- **Temporal accumulation is the window's default, MetalFX and none are menu choices**
  (owner, 2026-12-05). MetalFX at full resolution took 13 to 25 ms a frame (40 to 75 fps) and
  softened the picture (full screen at 4112 × 2580 it holds only 28 fps:
  [performance.md](performance.md)); accumulation keeps open faces exact for under 1 ms more than raw.
- **Accumulate the difference from the studio-only light, not the light itself** (step 7b-2):
  open faces need no history, so highlights don't smear on moving parts, and a mismatch between
  the two estimates only costs lag, never a wrong picture.
- **Jitter for MetalFX and the antialiasing** (step 7b-2, widened in 7d-1): raw frames have no
  edge resolve, so jitter would make every edge shimmer; accumulated frames are jittered when
  temporal antialiasing is on, since it resolves them ([Antialiasing](antialiasing.md)).
- **Swift and shader twins checked by a test, not shared:** the shader constants copied from
  Swift stay constants, checked by `LayoutCheckTests`, rather than being passed in as function
  constants or uniforms, so the drawing code didn't change (step 12-1).
- **Bad values are dropped and counted, and their cause fixed** (step 12-3): the accumulation
  keeps them out of its mean and the tracer drops a bad path for the studio-only light, so one
  fault can't spoil the picture for good; the count, and `BadPathTests` expecting 0 on the whole
  movement, keep a new fault from hiding behind the guard. The finite test reads the bits
  (`Finite.h`) because fast math may drop `isnan` and `isinf`.
- **A still's surface pass waits on the CPU for the last batch's tracing** (bug fix,
  2026-12-07). Committed while the GPU was still tracing, now and then the next batch's rays all
  found nothing (about 1 still in 60: one batch of 16 paths lost, shadows 1.8% too light) or the
  GPU hung (about 1 in 150). Metal's hazard tracking didn't stop it, nor did a GPU-side wait for
  an `MTLEvent` or declaring the acceleration structures used by the surface pass; keeping the
  queue to one or four command buffers didn't either. The cost is a gap of a fraction of a
  millisecond at each of 15 points. Window frames, one batch each, aren't changed.
- **The history follows identities, not meshes** (step 12-1): matching the meshes was tried and
  reverted (2026-12-06), since the hairspring swaps meshes almost every frame and the
  antialiasing restarted each time; `DrawItem.identity` stays the same through the swap.

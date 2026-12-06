# Depth of field

## What it does

Blurs what is nearer or farther than the point the camera turns round (the movement's center
until panned), as a camera lens does in a macro
photograph of a watch. Off by default; three apertures, from a little blur (f/16) to a lot (f/4).
It works with every lighting, in the window and in `--render`.

| Off | f/4 |
|---|---|
| ![The movement, all sharp](../images/depth-of-field-off.png) | ![The same at f/4: the middle sharp, the near and far parts blurred](../images/depth-of-field-f4.png) |

## How to use it

**View → Depth of Field**: Off, f/16, f/8 or f/4, kept between launches. The focus is always the
point the camera turns round (`OrbitCamera.target`, the middle of the movement's height until
panned, then wherever it was panned to), so
zooming in leaves less in focus, as with a real lens. With View → Show Statistics on, the
lighting line ends in the aperture (", f/8").

```
swift run Lepine --render frame.png --depth-of-field f/8                          # a ray-traced still
swift run Lepine --render frame.png --depth-of-field f/4 --ray-tracing window     # window frames; prints GPU time
```

`--depth-of-field` takes `off` (the default), `f/16`, `f/8` or `f/4`; anything else prints the
usage and exits with 2.

## How it works

A post-process on the finished picture, using each pixel's distance from the camera (its view
depth). It runs after the antialiasing, so the antialiasing's
history stays sharp and the blur needn't follow motion.

- **The lens.** A point at depth d spreads into a disc, its **circle of confusion**, of radius
  aperture / 2 × |d − focus| / d at the focus plane (a thin lens). The lens is taken to be a
  full-frame camera's (a 24 mm high sensor) seeing the camera's field of view at the focus
  distance: magnification m = 24 / the field's height there, focal length f = distance × m /
  (1 + m), aperture f / N (`DepthOfField.uniforms`). At the default distance (80 mm) and f/8,
  about 2 to 3 mm of depth is sharp. No disc's radius is more than 1/64 of the image's height, at most 40
  pixels, so the look is the same at any window size.
- **Three passes at half size** (`DepthOfField.metal`). `halveForDepthOfField` averages each 2 × 2
  block's light and keeps the block's nearest depth, so an outline keeps its part's depth.
  `findLargestBlur` finds the largest disc in each tile of 20 × 20 half-size pixels.
  `gatherDepthOfField` then blurs: each pixel looks round itself on a golden-angle spiral that
  evenly covers a disc as wide as the largest in the 3 × 3 tiles round it (Vogel's spiral; 0.5
  samples per square half-size pixel, 12 to 160), and takes in each sample whose own disc
  reaches it. Sharp regions therefore cost little. This is Gustafsson's single-pass gather
  ("Bokeh depth of field in a single pass", 2018) with the half-size image, tiles and sharp-pixel
  blend of Jimenez's "Next Generation Post Processing in Call of Duty: Advanced Warfare"
  (SIGGRAPH 2014).
- **Two rules keep edges right**, as a lens's occlusion does. A sample *behind* the pixel counts
  only as far as the pixel's own disc reaches: a sharp part keeps its outline against a blurred
  background. A sample *in front* spreads by its own disc: a blurred part in front veils what lies
  behind it, sharp or not. Light is read between half-size pixels (bilinear) only where the four
  depths agree within 2%, so a sharp part's color isn't mixed into what lies behind it.
- **Back to full size in the tone-mapping pass** (`composedLight` in `DepthOfField.h`, used by
  `toneMapDepthOfFieldFragment`), which saves writing and reading a full-size image. A blurred
  pixel takes the half-size blur, read from the four half-size pixels round it; a sharp one keeps
  its own full-size light, changed only as much as the gather changed its half-size light (a veil
  from in front); between a disc radius of 1 and 2 pixels it blends. Of the four half-size pixels, a sharp
  one counts only if its depth is near the pixel's (a bilateral upsample), so a sharp part's color
  doesn't bleed onto the blurred background beside it.
- **Steady outlines.** The depths are drawn with the antialiasing's jitter, a fraction of a pixel
  each frame, while the light is resolved onto the pixels. So a pixel takes a neighbor's depth
  where that is both nearer and sharper: the outline of a sharp part in front of a blurred one then
  doesn't flicker.
- **The background** counts as infinitely far, the most blurred, so a blurred part's edge blurs
  both ways. It is left out of the tiles' largest disc: nothing lies behind it to be gathered, and
  counted, it would send every background pixel round the largest spiral.

A studio-lit picture (with or without ambient occlusion) that isn't antialiased over time (a
still, or a window frame with antialiasing off) draws no depths of its own; with depth of field
on, its light pass also draws depths, into images `DepthOfField` keeps for that. Ray-traced
pictures and antialiased window frames have depths anyway.

## Files

- `Sources/Renderer/DepthOfField.swift`, `DepthOfField.metal`, `DepthOfField.h` (shared with
  `Shaders.metal`); changes in `FrameRenderer.swift` (`renderFrame`, `encodeStudioLight`),
  `Shaders.metal` (`toneMapDepthOfFieldFragment`), `Camera.swift` (`fNumber`)
- `Sources/LepineApp/Aperture.swift`; changes in `LepineApp.swift` (View → Depth of Field),
  `MovementView.swift`, `OrbitCamera.swift` (`camera(aperture:)`), `RenderCommand.swift`
  (`--depth-of-field`), `StatisticsOverlay.swift`
- `Tests/RendererTests/DepthOfFieldTests.swift` (listed in `scripts/gpu-tests.txt`);
  `Tests/AppTests/RenderCommandTests.swift`

## How it was checked

- `DepthOfFieldTests`: flat slabs (gray or dark) seen straight down from 20 mm, focused at
  z = 0, at f/4, 512 × 384; the expected blur is worked out from the thin lens in the test itself, not from
  the renderer's code.
  - `edgesBlurAsTheLensPredicts` (studio-lit still, ray-traced still, window frames ray-traced
    with accumulation): a slab 0.5 mm and 1 mm behind the focus; its edge rises from 10% to 90%
    over 1.37 × the lens's radius (a disc's segment), within 30% + 0.5 pixel.
  - `whatIsInFocusStaysSharp` (studio-lit still, window frames): a slab in focus is within 2 levels
    of the same picture without depth of field.
  - `aSharpPartKeepsItsOutlineAgainstABlurredBackground`: a dark slab in focus over a gray one
    1 mm behind; the dark side of the edge stays within 2 levels of the sharp picture.
  - `aBlurredPartInFrontVeilsWhatIsBehindIt`: a dark slab 1 mm in front over a gray one in focus;
    the dark share across the edge follows a disc's segment within 0.15.
- `RenderCommandTests.depthOfFieldIsOffUnlessAsked`.
- Faults planted one at a time: samples behind counted by their own disc
  (`aSharpPartKeepsItsOutlineAgainstABlurredBackground` and `aBlurredPartInFrontVeilsWhatIsBehindIt`
  failed); every half-size pixel counted in the upsample whatever its depth
  (`whatIsInFocusStaysSharp` failed, 51 levels) (one-off, step 7d-2).
- Flicker at an in-focus outline over a blurred background, 16 window frames after 32 to settle,
  largest frame-to-frame change near the edge: studio 24 levels without depth of field, 35 at f/4
  before the neighbor-depth rule, 24 after; ray-traced with accumulation 11, 20, 11 (one-off,
  step 7d-2).
- GPU time per window frame, `--ray-tracing window` at 4080 × 2422, 10:08:30, M4 Max: off 6.71 ms,
  f/16 7.44, f/8 7.67, f/4 8.26 (one-off, step 7d-2).
- The running app, full screen at 4112 × 2580, ray-traced with accumulation, driven by desktop
  control: 120 fps at every aperture; GPU time off 7.5 ms, f/16 7.9, f/8 8.2, f/4 13.8 to 14.1.
  Apertures switched about 20 times with and without ray tracing, windowed and full screen,
  zoomed and orbited: no stray colors (one-off, step 7d-2).

## Not checked

- The look of the blur on the real movement against a photograph: judged by eye only.
- How a moving blur looks while orbiting: by eye only.

## Known limits

- At f/4 full screen the window's GPU time (about 14 ms) is over a 120 Hz frame's 8.3 ms;
  f/16 and f/8 fit. Offscreen the same frame measures 8.3 ms; why the window's is higher is not
  known. Accepted as it is (owner, 2026-12-06).
- Once, early in the step, large green patches appeared in the window while apertures were being
  switched, grew over a second or two and stayed; they could not be made to appear again, by
  hand or in a test switching apertures over hundreds of frames. If they return, View → Depth
  of Field → Off tells which holds them: depth of field (they go at once) or a frame-to-frame
  history (they fade or stay).
- A disc's radius is at most 40 pixels; blur farther out of focus is capped there.
- The focus is fixed at the orbit target; there's no clicking to focus.
- Blur is gathered at half size: a very thin part far out of focus can lose its color into what
  is behind it.

## Decisions

- **A post-process from depth, not lens sampling in the ray tracer** (step 7d-2): it works with
  every lighting, costs under 2 ms offscreen at f/4, and leaves the antialiasing and denoisers
  untouched.
- **After the antialiasing** (step 7d-2): the history then stays sharp, and the blur needn't
  follow motion vectors.
- **Off by default; Off, f/16, f/8, f/4** (owner, 2026-12-06).
- **A full-frame lens focused on the orbit target** (step 7d-2): the look of a macro photograph;
  click-to-focus is in `docs/ideas.md`.
- **Behind samples count only within the pixel's own disc** (step 7d-2): Gustafsson lets them
  reach twice as far, which widened edges against the background.
- **The background is left out of the tiles' largest disc** (step 7d-2): counted, it sent every
  background pixel round 160 samples (13 ms at 4080 × 2422).

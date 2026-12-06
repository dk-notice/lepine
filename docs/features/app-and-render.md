# App window and offscreen render

## What it does

Lepine opens a window and draws the movement with Metal, up to 120 times a second (the display's
refresh rate), at the current local time. Drag to turn the watch round, scroll or pinch to zoom.
The `--render` command draws one frame without a window, at the current time or a chosen one,
from the back or the dial side, and saves it as a PNG.

For now the movement is the going train ([Going train](going-train.md)), the escapement
([Escapement](escapement.md)) and balance ([Balance and hairspring](balance.md)), with the motion
works and hands ([Motion works and hands](motion-works-and-hands.md)), the dial ([Dial](dial.md))
and the plates and bridges ([Frame](frame.md)), each in its material and lit by a photographed
studio ([Materials and lighting](materials-and-lighting.md)), on a dark gray background, sRGB
(30, 30, 32).

![The going train at 10:08:30](../images/going-train.png)

## How to use it

```
swift run Lepine                                             # open the window
swift run Lepine --render frame.png                          # a 1280x800 PNG at the current time
swift run Lepine --render frame.png --size 1920x1080         # any size up to 16384x16384
swift run Lepine --render frame.png --time 10:08:30          # at a chosen time of day
swift run Lepine --render frame.png --time 10:08:30.25       # fractions of a second too
swift run Lepine --render frame.png --view dial              # from the dial side (default: back)
swift run Lepine --render frame.png --dial full              # ring (default), full or none
swift run Lepine --render frame.png --frame off              # without the plates and bridges
swift run Lepine --render frame.png --ray-tracing off        # no ray tracing: ambient occlusion
swift run Lepine --render frame.png --ray-tracing window     # as the window draws it
swift run Lepine --render frame.png --samples 64             # fewer ray-traced samples a pixel
swift run Lepine --render frame.png --antialiasing off       # jagged edges, for comparison
swift run Lepine --render frame.png --depth-of-field f/8     # a lens's blur: off (default), f/16, f/8 or f/4
```

The window opens at 1280×800 points, looking at the back. Drag left or right to turn the watch
about the vertical (all the way round, to the dial and back), up or down to tilt it (up to
straight above or below). Scroll, or pinch on a trackpad, to zoom between 25 and 250 mm from
the movement's center. Each window keeps its own view. View → Dial picks the dial for every
window ([Dial](dial.md)); View → Frame shows or hides the plates and bridges ([Frame](frame.md));
View → Ray Tracing, View → Denoiser and View → Ambient Occlusion choose how every window is lit
([Ray tracing](ray-tracing.md), [Ambient occlusion](ambient-occlusion.md)); View → Antialiasing
smooths edges, on by default ([Antialiasing](antialiasing.md)); View → Depth of Field blurs
what is out of focus, off by default ([Depth of field](depth-of-field.md)); View → Speed slows every window to 1/10 or 1/100 of real time, or back
([Balance and hairspring](balance.md)), and always starts at Real Time. View → Show Statistics
(off by default) puts a small box in the bottom left corner of every window, updated every half
second (below). Closing the last window quits the app. If Metal can't start (for
example, on a GPU without Metal 3), the window shows "Lepine can't draw:" and the reason.

### Statistics overlay

A debugging aid for comparing the lighting modes' cost. For example, at 4080 × 2422 pixels on an
M4 Max (back view, frame hidden):

```
120 fps
GPU 6.9 ms, slowest 7.6 ms
Ray-traced, accumulation, antialiased
4080 × 2422 px
```

- **fps:** frames the window actually drew in the last half second, per second. The display
  asks for 120; fewer means frames took too long (or macOS slowed the window down).
- **GPU:** how long the GPU worked on each frame, the mean and the slowest over the last half
  second, in milliseconds: each of the frame's command buffers from start to end, added up, as
  `--ray-tracing window` prints offscreen. Gaps where the GPU waited don't count. A 120 Hz frame
  has 8.3 ms. "GPU –" means no time has come back yet.
- **Lighting:** "Ray-traced, accumulation", "Ray-traced, MetalFX", "Ray-traced, no denoiser",
  "Ambient occlusion" or "Studio light" (the window's five lightings), followed by
  ", antialiased" while temporal antialiasing runs (not with MetalFX or no denoiser), then the
  aperture while depth of field is on (", f/8").
- **Size:** the drawable's size in pixels (the window's size in points times the display's
  scale).

Like View → Dial, Frame, the lighting items, Antialiasing and Depth of Field (not Speed), it is kept between launches (`showsStatistics` in the app's user
defaults, so `defaults write Lepine showsStatistics -bool true` turns it on from a terminal;
for `build/Lepine.app` the domain is `io.github.dk-notice.lepine`).

`--render` anywhere on the command line switches to rendering; without it, other arguments are
ignored and the window opens. The options can come in any order. `--view` takes `dial` (straight at the dial), `back` (the
back, tilted 35°, as the window opens) or `back-flat` (straight at the back, for judging how flat
parts sit against each other, such as the escapement's stones and teeth). `--dial` takes `ring`, `full` or `none` (default
`ring`, whatever the window's setting); `--frame` takes `on` (the default) or `off`;
`--ray-tracing` takes `on` (the default), `off` or `window`, `--denoiser` (with `window` only)
`accumulation`, `metalFX` or `none`, `--ambient-occlusion` (with `off` only) `on` (the default)
or `off`, `--samples` a whole number from 1 to 16384 (default 256), `--antialiasing` `on`
(the default) or `off`, and `--depth-of-field` `off` (the default), `f/16`, `f/8` or `f/4`
([Ray tracing](ray-tracing.md), [Ambient occlusion](ambient-occlusion.md),
[Antialiasing](antialiasing.md), [Depth of field](depth-of-field.md)). `--time` takes hours, minutes
and seconds separated by colons, digits only, with optional decimals on the seconds: hours 0–23,
minutes 0–59, seconds below 60 (`10:08:30`, `9:5:0.25`). It is the dial reading, so no date or
time zone is involved. On success it prints `Wrote <w>x<h> frame to <absolute path>` and exits with 0. An
unknown or extra argument, a missing file name, a file name starting with `--`, a bad `--size` or
a bad `--time` (such as `25:00:00`, `10:08` or `10:08:1e1`), a `--view` other than `dial`,
`back` or `back-flat`, a `--dial` other than `ring`, `full` or `none`, a `--frame` other
than `on` or `off`, a `--ray-tracing` other than `on`, `off` or `window`, a bad `--denoiser` or
one without `--ray-tracing window`, a bad `--ambient-occlusion` or one without `--ray-tracing off`,
a bad `--samples`, a bad `--antialiasing` or a bad `--depth-of-field` prints the usage and exits with 2. If
rendering or writing the file fails, it prints the reason and exits with 1. It doesn't create
folders, so `--render build/frame.png` needs `build/` to exist. The file is always a PNG
(opaque, tagged sRGB), whatever its extension.

## How it works

- `LepineMain` checks the command line. With `--render` it runs `RenderCommand`; otherwise it
  starts the SwiftUI app (`LepineApp`).
- `MovementScene` (App module) is built once: it asks Geometry for each part's mesh and uploads
  it, for one calibre (the 6497 unless another is given). For any `WatchTime` and camera it
  returns a `RenderScene`: the camera, and each part's mesh, placement and material, plus the
  hairspring's mesh nearest the balance's angle and the dial in the style asked for. Each is
  placed through the calibre's tree of frames from one `Calibre.pose(at:)` per frame; the
  part's own turn (its arbor's angle plus its `mountingAngle`) is done in single precision so
  pictures match the ones from before the tree ([calibres.md](calibres.md)). The window and `--render` use the
  same scene, so a still frame shows the window's parts and positions at that time; `--render`
  ray-traces it unless `--ray-tracing off`, which gives the window's look with ray tracing off
  exactly; `--ray-tracing window` gives its look with ray tracing on.
- `FrameRenderer` (Renderer module) owns the Metal objects: the device, an `MTLCommandQueue` (the
  Metal 3 API), the shader pipeline and the uploaded meshes (`GPUMesh`).
  `renderFrame(_:into:lighting:antialiasing:drawable:history:gpuTimeHandler:)` draws a `RenderScene` into any render pass with a
  color and a depth attachment (a window's drawable or a texture), lit by the studio alone,
  with ambient occlusion or ray-traced (`Lighting`), and returns the command buffers it committed. It also prepares the
  studio light once (`StudioEnvironment`), and the ray tracing on its first ray-traced frame
  ([Ray tracing](ray-tracing.md)).
- The shaders (`Shaders.metal`) are compiled at build time into the Renderer's resource bundle.
  Each vertex is turned by its part's transform and projected by the `Camera`. Each pixel is lit
  by its material and the studio into a high-range image, antialiased
  ([Antialiasing](antialiasing.md)), optionally blurred by depth of field ([Depth of field](depth-of-field.md),
  blended in as the last pass reads it), which a last pass tone-maps into the target ([Materials and lighting](materials-and-lighting.md)).
- The window is an `MTKView`, wrapped for SwiftUI by `MovementView`. For each frame,
  `WindowRenderer` reads the clock (`WatchClock`: `Date()` in the current time zone, or slowed
  time while View → Speed is slowed; all windows share one), asks the scene for that
  time seen from the window's camera and passes it to the renderer. All windows share one
  renderer and one scene.
- While View → Show Statistics is on, `WindowRenderer` hands `renderFrame` a GPU-time handler:
  the Renderer adds it to the frame's last command buffer before the commit, and when that buffer
  completes (on a Metal thread) it passes the frame's GPU time, `FrameRenderer.gpuTime(of:)`.
  The handler posts it to a `GPUTimeMailbox` (a lock-protected list), so the frame never waits;
  each drawn frame, the window collects the times that have arrived into `FrameStatistics`,
  which returns a summary every half second for the `StatisticsOverlay` label (an AppKit text
  field on top of the Metal view, so it costs nothing in the frame and stays in full screen).
  A gap in drawing longer than half a second (window minimized) starts the count again. Hidden,
  nothing is measured.
- `OrbitCamera` (App) is the viewer's position: yaw about the vertical, pitch, and distance from
  (0, 0, −1), the middle of the movement's height. Its offset from that point is +Z turned by
  pitch about X, then yaw about Y; "up" is +Y turned the same way, so it never lines up with the
  view direction. The view (`OrbitingMTKView`, an `MTKView`) turns mouse drags into yaw and
  pitch (0.01 rad a point) and scroll and pinch into zoom. `--view` picks the `dial`, `back` or
  `back-flat` preset.
- Offscreen, `renderOffscreen(_:width:height:lighting:)` draws into a shared-memory texture,
  with a depth texture that lives only in GPU tile memory. It waits for the GPU (reporting a GPU
  error from any of the frame's command buffers) and returns an `OffscreenImage` (the pixel bytes). That image can write itself as a PNG
  through ImageIO.
- `WatchTime` (Movement module) turns a moment and a time zone into the dial reading: seconds
  since local midnight.

## Files

- `Sources/LepineApp/LepineMain.swift`, `LepineApp.swift`, `MovementView.swift`,
  `MovementScene.swift`, `OrbitCamera.swift`, `RenderCommand.swift`, `WatchClock.swift`,
  `FrameStatistics.swift`, `StatisticsOverlay.swift`, `Aperture.swift`, `Finishes.swift`
- `Sources/Renderer/FrameRenderer.swift`, `Shaders.metal`, `Camera.swift`, `RenderScene.swift`,
  `GPUMesh.swift`, `OffscreenImage.swift`; materials and the studio:
  [Materials and lighting](materials-and-lighting.md)
- `Sources/Movement/WatchTime.swift`
- `Tests/RendererTests/OffscreenImageTests.swift`, `Tests/MovementTests/WatchTimeTests.swift`,
  `Tests/AppTests/ReferenceImageTests.swift`, `Tests/AppTests/RenderCommandTests.swift`,
  `Tests/AppTests/FrameStatisticsTests.swift`

## How it was checked

- `OffscreenImageTests`: a frame has the requested size; the background comes out within 1 of its
  stored sRGB value (the linear-to-sRGB round trip); a small slab in front of the camera is drawn
  lit in the middle of the frame while the corners stay background.
- `ReferenceImageTests`: the whole scene, built by `MovementScene` and rendered by
  `RenderCommand.render` exactly as `--render` does, matches stored images
  ([Dial](dial.md), [Frame](frame.md), [Ray tracing](ray-tracing.md)). `RenderCommandTests`:
  `--dial`, `--view`, `--frame`, `--ray-tracing`, `--denoiser`, `--samples`, `--antialiasing` and
  `--depth-of-field` parsing.
- `FrameStatisticsTests`: 60 frames at 120 a second give one summary of 120 fps, and the next
  period counts afresh; the mean and slowest GPU time of a period, not carried into the next;
  `reset()` and a 10-second gap in drawing start the count again; the mailbox hands each time
  over once.
- The statistics overlay: window captures at 4080 × 2422 showed it in the bottom left corner,
  readable over the dark background, with ambient occlusion (114 fps, GPU 3.1 ms, slowest
  3.3 ms) and ray-traced with accumulation (120 fps, GPU 6.3 ms, slowest 6.8 ms), the setting
  turned on with `defaults write` (one-off, 2026-12-05). The menu item itself was tried by hand.
- `WatchTimeTests`: local wall-clock time, midnight, the same moment in two time zones, the day
  clocks go forward (03:30 reads 03:30 although only 2.5 hours have passed), and wrapping of
  values outside one day.
- Stills of the train at chosen times and window screenshots: see
  [Going train](going-train.md), "How it was checked".
- `--time` refused `25:00:00`, `10:61:00`, `10:08`, `abc`, `10:08:-1`, `10:08:60`, `10:08:1e1`,
  `+5:08:30` and `10.5:08:00` with exit code 2, and rendered `23:59:59.5` (one-off, step 2).
- After the move to the Metal 3 API, the tests, a `--render` PNG and a window screenshot showed
  the same gray background as before, with no validation message (one-off, step 2).
- Full screen, resizing, and a second window (File → New Window, then closing one) all worked,
  tried by hand (one-off, step 1).
- `--render --view dial` and `--view back` at several times were looked at; `--view side` printed
  the usage and exited with 2. Two window captures 1.5 s apart differed, and with Metal API
  validation on the app printed only the validation banner (one-off, step 4a).

## Not checked

- Frame rate in the window: View → Show Statistics shows it, but no test checks it (step 8);
  `--ray-tracing window` prints offscreen GPU times ([Ray tracing](ray-tracing.md)).
- Argument parsing other than `--dial`, `--view`, `--frame`, `--ray-tracing`, `--denoiser` and
  `--samples`,
  and the orbit camera, have no test.
- Drag, scroll and pinch in the window: desktop-control tools can't drive the app while it is a
  bare executable rather than a `.app`, so these are tried by hand.

## Known limits

- Runs from `swift run`, not as a double-clickable `Lepine.app`. There is no icon or About
  window yet; the About window is planned for step 8.
- Errors while drawing a window frame go only to the system log.
- The statistics' GPU times arrive a frame or two after their frames, so each half second's
  numbers are the times that arrived in it, not exactly its frames'.
- The camera always turns round the movement's center: there is no panning, so zooming in
  closely shows only the middle.
- Each window frame is posed at the moment it is encoded, not the moment it reaches the screen.
  The difference is a few milliseconds and varies. That's invisible on a wheel turning once a
  minute, but enough to make a fast part (the balance) judder. Posing at the display's
  presentation time belongs to step 8's smoothness work.

## Decisions

- **Render targets use `bgra8Unorm_srgb`.** The GPU works in linear color, as lighting needs,
  and converts to sRGB on write (the lighting itself is drawn first into a half-float image and
  tone-mapped: [Materials and lighting](materials-and-lighting.md)). So the background is stored as sRGB bytes and
  converted to linear for the clear color (step 1).
- **`MTKView` for the window,** rather than a hand-made `CAMetalLayer` and display link.
  It is less code, and it handles resizing and the display's refresh rate (step 1).
- **The Metal 3 API, not Metal 4** (owner, 2026-12-04; `CLAUDE.md`). Step 1 was written for
  Metal 4 with command allocators, residency sets and a 10-second GPU wait; step 2 replaced it.
  Metal 3 needs no frame-pacing code: nothing the GPU reads is rewritten between frames (per-draw
  values go in with each draw call), and the window's drawable pool limits how far the CPU runs
  ahead. The offscreen path waits for its command buffer and reports a GPU error; a hung GPU is
  stopped by the system's own watchdog, which sets that error (step 2).
- **Shaders compiled at build time** from `Shaders.metal` (SwiftPM puts the compiled library in
  the module's resource bundle), not from a source string at run time, so shader errors stop the
  build (step 2).
- **One scene for the window and `--render`** (`MovementScene`), so a still frame is a faithful
  check of the window's parts and positions (step 2); `--ray-tracing window` renders the
  window's lighting too (step 7b-2).
- **Orbit camera round the movement's center, (0, 0, −1),** starting at the back tilted 35°, so
  the train side and the wheels' thickness show; 30° field of view, 80 mm away, so the whole
  Ø 36.6 mm movement (ETA) will fit. The dial preset looks straight on, as a watch is
  photographed, so the time reads plainly (step 2; moved back in step 3; orbit in step 4a).
- **Yaw and pitch, pitch stopped at ±90°,** so dragging up and down never flips the picture
  over; zoom kept between 25 mm (the nearest part stays well in front of the 1 mm near plane)
  and 250 mm (step 4a).
- **No app bundle yet.** `swift run` is enough to work on it. When run without a
  bundle, the app sets itself to a regular app (Dock icon, window in front) at launch (step 1).
- **`WatchTime` is built from the wall-clock offset,** not from time elapsed since midnight, so
  the dial follows daylight-saving changes (step 1).

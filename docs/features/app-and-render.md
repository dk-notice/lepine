# App window and offscreen render

## What it does

Lepine opens a window and draws the movement with Metal, 120 times a second by default (Performance →
Frame Rate: 120, 60 or 30; a display that refreshes more slowly limits it), at the current local
time, each frame posed for the moment it reaches the screen. Drag to turn the watch round, shift-drag or right-drag
to move it sideways, scroll or pinch to zoom. The `--render` command draws one frame without a
window, at the current time or a chosen one, from the back or the dial side, and saves it as a
PNG. `--video` makes a movie of such frames ([Video export](video-export.md)).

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

The settings are in menus by what they change; each is kept between launches except the speed:

| Menu | Items |
|---|---|
| View | Reset View (⌘0), Show Statistics, Enter Full Screen |
| Movement | Dial, Frame, Finishes |
| Lighting | Ray Tracing, Lamp Shadows, Moving Light, Ambient Occlusion, Denoiser |
| Image | Antialiasing, Depth of Field |
| Time | The speeds from 1/1000 to ×3600, Paused, Faster (⌘]), Slower (⌘[) |
| Performance | Frame Rate, Ray Tracing Paths, Resolution Scaling |

An item that does nothing in the current lighting is greyed out: Ambient Occlusion with ray
tracing on, Denoiser and Ray Tracing Paths with it off, Resolution Scaling unless ray tracing
uses the accumulation.

The window opens at 1280×800 points, looking at the back. Drag left or right to turn the watch
about the vertical (all the way round, to the dial and back), up or down to tilt it (up to
straight above or below). Shift-drag, or drag with the right mouse button, to move it across
the window (pan): what is in focus under the pointer (at the depth of the point in the middle)
follows the pointer, at any zoom, and dragging then turns the watch round the point that is now
in the middle. Panning stops when that point is 30 mm from the movement's center, which keeps
part of the movement in view at the starting zoom. Scroll, or pinch on a trackpad, to zoom
between 25 and 250 mm from that point. View → Reset View (⌘0) brings the front window back to
the starting view: the back, tilted, centered. Each window keeps its own view. Movement → Dial
picks the dial for every window ([Dial](dial.md)); Movement → Frame shows or hides the plates and bridges ([Frame](frame.md));
Movement → Finishes switches each machined finish ([Finishes](finishes.md));
Lighting → Ray Tracing (Off, Shadows, Shadows and Reflections), Lighting → Lamp Shadows, Lighting → Denoiser
and Lighting → Ambient Occlusion choose how every window is lit
([Ray tracing](ray-tracing.md), [Ambient occlusion](ambient-occlusion.md)), Lighting → Moving Light
turns the studio slowly round the movement ([Moving light](moving-light.md)), and Performance → Ray
Tracing Paths how many paths a pixel the window traces ([Performance](performance.md)); Image → Antialiasing
smooths edges, on by default ([Antialiasing](antialiasing.md)); Image → Depth of Field blurs
what is out of focus, off by default ([Depth of field](depth-of-field.md)); Performance → Frame Rate
draws 120, 60 or 30 frames a second, kept between launches (fewer frames use less power but
don't make each frame look better); the Time menu runs every window slower, faster or paused, and back to real time
([Speed](speed.md)), and always starts at Real Time. View → Show Statistics
(off by default) puts a small box in the bottom left corner of every window, updated every half
second (below). Lepine → About Lepine shows the icon, the version, what Lepine is, the credits
(with links) and the license. View → Enter Full Screen fills the screen. Closing the last window quits the app. If Metal can't start (for
example, on a GPU without Metal 3), the window shows "Lepine can't draw:" and the reason.

### Statistics overlay

A debugging aid for comparing the lighting modes' cost. For example, at 4080 × 2422 pixels on an
M4 Max (back view, frame hidden):

```
120 fps
GPU 6.9 ms, slowest 7.6 ms
GPU 99% busy, 1578 MHz, 48.2 W
GPU memory 1.84 GB, app CPU 21%
Ray-traced, accumulation, 1 path, antialiased
4080 × 2422 px
```

- **fps:** frames the window actually drew in the last half second, per second. The display
  link asks for Performance → Frame Rate's choice (120 by default); fewer means frames took too long (or macOS slowed the window down).
- **GPU:** how long the GPU worked on each frame, the mean and the slowest over the last half
  second, in milliseconds: each of the frame's command buffers from start to end, added up, as
  `--ray-tracing window` prints offscreen. Gaps where the GPU waited don't count. A 120 Hz frame
  has 8.3 ms. "GPU –" means no time has come back yet.
- **GPU busy, clock, watts** (step 14a-3): the share of time the whole GPU was busy (any app's
  work, not only Lepine's), its mean clock while working, and its power, as macOS reports them,
  without `sudo`. The clock and watts are means over the half second before the one the fps
  line covers; the busy share is the GPU driver's own figure, read at the end of that half second.
- **GPU memory, app CPU** (step 14a-3): the GPU memory Lepine holds now (Metal's
  `currentAllocatedSize`: textures, buffers, acceleration structures; MB and GB of 2^20 and 2^30
  bytes, as Activity Monitor counts), and Lepine's CPU time over the half second before as a
  share of one core, as Activity Monitor shows it (over 100% when several threads run).
- A reading shows "–" when macOS won't give it (say, after a macOS update moves it), for about a
  second after the statistics start (a mean needs two samples), and the clock while the GPU did
  no work; the others stay. There are no CPU watts and no temperatures (Decisions, below).
- **Lighting:** "Ray-traced, accumulation", "Ray-traced, MetalFX", "Ray-traced, no denoiser",
  "Ambient occlusion" or "Studio light" (the window's five lightings), followed by
  the paths a pixel each frame traces while ray-traced (", 3 paths"), then
  ", antialiased" while temporal antialiasing runs (not with MetalFX or no denoiser), then the
  aperture while depth of field is on (", f/8").
- **Size:** the drawable's size in pixels (the window's size in points times the display's
  scale).

Like the other menu settings (not the speed), it is kept between launches (`showsStatistics` in the app's user
defaults, so `defaults write Lepine showsStatistics -bool true` turns it on from a terminal;
for `build/Lepine.app` the domain is `io.github.dk-notice.lepine`).

`--render` anywhere on the command line switches to rendering; without it, the window opens,
listening for text commands if `--control` is given ([Control channel](control-channel.md)), and
other arguments are ignored. The options can come in any order. `--view` takes `dial` (straight at the dial), `back` (the
back, tilted 35°, as the window opens) or `back-flat` (straight at the back, for judging how flat
parts sit against each other, such as the escapement's stones and teeth). `--dial` takes `ring`, `full` or `none` (default
`ring`, whatever the window's setting); `--frame` takes `on` (the default) or `off`;
`--ray-tracing` takes `on` (the default), `off` or `window`, `--denoiser` (with `window` only)
`accumulation`, `metalFX` or `none`, `--ambient-occlusion` (with `off` only) `on` (the default)
or `off`, `--finishes` `all` (the default), `none` or names from `cotes,perlage,graining,bluing`
joined by commas ([Finishes](finishes.md)), `--samples` a whole number from 1 to 16384 (default 256), `--antialiasing` `on`
(the default) or `off`, `--reflections` (not with `--ray-tracing off`) and `--lamp-shadows` `on`
(the default) or `off`, `--depth-of-field` `off` (the default), `f/16`, `f/8` or `f/4`, and
`--scaling` (with `--ray-tracing window` and the accumulation only) `off` (the default), `50` or
`33`, and `--light-turn` a plain number of degrees up to 3600 either way (default 0;
[Moving light](moving-light.md)) ([Ray tracing](ray-tracing.md), [Resolution scaling](resolution-scaling.md), [Ambient occlusion](ambient-occlusion.md),
[Antialiasing](antialiasing.md), [Depth of field](depth-of-field.md)). `--time` takes hours, minutes
and seconds separated by colons, digits only, with optional decimals on the seconds: hours 0–23,
minutes 0–59, seconds below 60 (`10:08:30`, `9:5:0.25`). It is the dial reading, so no date or
time zone is involved. On success it prints `Wrote <w>x<h> frame to <absolute path>` and exits with 0. An
unknown or extra argument, a missing file name, a file name starting with `--`, a bad `--size` or
a bad `--time` (such as `25:00:00`, `10:08` or `10:08:1e1`), a `--view` other than `dial`,
`back` or `back-flat`, a `--dial` other than `ring`, `full` or `none`, a `--frame` other
than `on` or `off`, a `--ray-tracing` other than `on`, `off` or `window`, a bad `--denoiser` or
one without `--ray-tracing window`, a bad `--ambient-occlusion` or one without `--ray-tracing off`,
a bad `--reflections` or `--lamp-shadows`, `--reflections` with `--ray-tracing off`,
a bad `--finishes`, a bad `--light-turn`, a bad `--samples`, a bad `--antialiasing`, a bad `--depth-of-field`, or a
`--scaling` other than `off`, `50` or `33` or without `--ray-tracing window` and the accumulation prints the usage and exits with 2. If
rendering or writing the file fails, it prints the reason and exits with 1. It doesn't create
folders, so `--render build/frame.png` needs `build/` to exist. The file is always a PNG
(opaque, tagged sRGB), whatever its extension.

### App bundle and icon

`scripts/make-app.sh` makes `build/Lepine.app`: the release build, the renderer's resources, an
Info.plist with the version and the icon, signed ad hoc for this Mac. The version is written
once, as `AboutPanel.version`; the script reads it from that line. The icon is rendered by the
app itself each time: the dial side at 10:08:30, 1024 × 1024, ray-traced, which
`scripts/make-icon.swift` shrinks to 724 × 724 inside an 824 × 824 rounded square of the
background color (a 50-pixel margin) on a transparent 1024 canvas (Apple's macOS icon grid), and `iconutil` packs into `AppIcon.icns` at
16 to 1024 pixels. Nothing of the icon is committed. Building the app takes a few seconds more
for the render.

`scripts/make-release.sh <tag>` makes the downloadable app for a GitHub Release,
`build/release/Lepine-<tag>.zip`: it builds the tag in a scratch checkout with that tag's own
`make-app.sh`, re-signs with the Developer ID certificate and the hardened runtime, has Apple's
notary service check it, staples the approval to the app and zips it. How to run it:
`docs/howto.md`, "Releasing a version". It needs the network, the Developer ID certificate and a
tag whose source has `scripts/make-app.sh`; it has no automated test.

## How it works

- `LepineMain` checks the command line. With `--render` it runs `RenderCommand`; otherwise it
  starts the SwiftUI app (`LepineApp`).
- `MovementScene` (App module) is built once: it asks Geometry for each part's mesh and uploads
  it, for one calibre (the 6497 unless another is given). For any `WatchTime` and camera it
  returns a `RenderScene`: the camera, and each part's mesh, placement and material, plus the
  hairspring's mesh nearest the balance's angle and the dial in the style asked for. Each is
  placed through the calibre's tree of frames from one `Calibre.pose(at:)` per frame; the
  part's own turn (its arbor's angle plus its `mountingAngle`) is done in single precision so
  pictures match the ones from before the tree ([calibres.md](calibres.md));
  `MovementSceneTests` checks every part lands where `Calibre.transform` puts it. Each item
  carries an identity for the window's history: the moving parts by their place in the
  calibre's list, then the hairspring, the dial, its printing and the frame parts. The window and `--render` use the
  same scene, so a still frame shows the window's parts and positions at that time; `--render`
  ray-traces it unless `--ray-tracing off`, which gives the window's look with ray tracing off
  exactly; `--ray-tracing window` gives its look with ray tracing on.
- `FrameRenderer` (Renderer module) owns the Metal objects: the device, an `MTLCommandQueue` (the
  Metal 3 API), the shader pipeline and the uploaded meshes (`GPUMesh`).
  `renderFrame(_:into:lighting:antialiasing:drawable:minimumPresentationInterval:history:liveSamplesPerPixel:timingHandler:captureHandler:)` draws a `RenderScene` into any render pass with a
  color and a depth attachment (a window's drawable or a texture), lit by the studio alone,
  with ambient occlusion or ray-traced (`Lighting`), and returns the command buffers it committed. It also prepares the
  studio light once (`StudioEnvironment`), and the ray tracing on its first ray-traced frame
  ([Ray tracing](ray-tracing.md)).
- The shaders (`Shaders.metal`) are compiled at build time into the Renderer's resource bundle.
  Each vertex is turned by its part's transform and projected by the `Camera`. Each pixel is lit
  by its material and the studio into a high-range image, antialiased
  ([Antialiasing](antialiasing.md)), optionally blurred by depth of field ([Depth of field](depth-of-field.md),
  blended in as the last pass reads it), which a last pass tone-maps into the target ([Materials and lighting](materials-and-lighting.md)).
- The window is an `MTKView`, wrapped for SwiftUI by `MovementView`, paused so its own timer
  never draws. `WindowRenderer` draws it from a display link (`NSView.displayLink`, which
  follows the window from screen to screen) whose frame-rate range is Performance → Frame Rate's
  choice. The link gives each frame's target, the refresh it is meant for. The frame is posed
  for target + the presentation delay (`PresentationDelay`): how long after its target a frame
  has really been reaching the screen, learned from Metal's presented handlers (smoothed over
  about 10 frames, learned again on a frame-rate change). For that moment `WindowRenderer`
  reads the clock (`WatchClock`: the local time, or another speed's time while the Time menu isn't Real Time;
  all windows share one), asks the scene for that time seen from the window's camera and passes
  it to the renderer. All windows share one renderer and one scene.
- Below the screen's refresh rate (60 or 30 on a 120 Hz screen) the renderer presents each
  frame with `present(_:afterMinimumDuration:)` at the chosen interval, so frames keep an even
  gap; at the screen's own rate it presents as soon as it can.
- The control channel's `frames <seconds>` records each frame's preparation time (CPU), GPU
  time and time on screen against the moment it was posed for (`FrameCheck`), and reports
  missed refreshes, frames never shown and how far poses missed
  ([control-channel.md](control-channel.md)).
- Each GPU pass has a name (`GPUPass`) and a label ("Ray tracing", "Surfaces (G-buffer)",
  "Accumulation", "Tone mapping", …), set where its encoder is made, so a Metal System Trace
  (`xctrace`) shows each pass's time by name (step 11a). The window also times each pass itself
  from the GPU's timestamp counters (`PassTimer`, step 11b; [control-channel.md](control-channel.md),
  "Measuring").
- While View → Show Statistics is on, with `--control`, during a `frames` check, or while Fill
  the GPU chooses the paths, `WindowRenderer` hands `renderFrame` a timing handler:
  the Renderer adds it to the frame's last command buffer before the commit, and when that buffer
  completes (on a Metal thread) it passes the frame's `FrameTiming`: its GPU time,
  `FrameRenderer.gpuTime(of:)`, and each pass's time.
  The handler posts it to a `GPUTimeMailbox` (a lock-protected list), so the frame never waits;
  each drawn frame, the window collects the times that have arrived into `FrameStatistics`,
  which returns a summary every half second for the `StatisticsOverlay` label (an AppKit text
  field on top of the Metal view, so it costs nothing in the frame and stays in full screen).
  A gap in drawing longer than half a second (window minimized) starts the count again. Hidden,
  nothing is measured, unless `--control` is on: then frames are measured all the time, for the
  control channel's `stats`.
- At the end of each half second the window also asks `MacReadings` (one for the app) for the
  Mac's readings. A sample takes about 4 ms, so it is taken on a queue of its own and the window
  shows the last one that arrived: the half second before (a second window whose period ends
  later may show the fresh one). Several windows share one reading a period. The GPU's busy share
  is the `IOAccelerator` service's "Device Utilization %" (public IOKit calls, but an
  undocumented property that a macOS update could move). The app's CPU is `CLOCK_PROCESS_CPUTIME_ID` over the wall time between
  readings. `PowerReport` reads IOReport, the counters `powermetrics` uses: Apple's, but private
  (no header), so `/usr/lib/libIOReport.dylib` is opened at run time and a missing function or
  channel gives "–". "Energy Model" / "GPU Energy" counts nanojoules (watts = energy over the
  interval); "GPU Stats" / "GPU Performance States" / "GPUPH" gives the time in each clock state,
  matched to the frequencies in the `pmgr` device's `voltage-states9` (on the M4 Max OFF then
  15 states, 338 to 1578 MHz). The clock is each working state's frequency weighted by its time;
  states named OFF, IDLE or DOWN are left out. Channel names and the table follow macmon
  (Rust, MIT, its file sources.rs). After a gap longer than 2 s (statistics hidden a while) the
  old reading is dropped and the next gives no watts, clock or CPU, rather than the gap's mean.
- `OrbitCamera` (App) is the viewer's position: yaw about the vertical, pitch, and distance from
  its `target`, which is (0, 0, −1), the middle of the movement's height, until panned. Its
  offset from the target is +Z turned by pitch about X, then yaw about Y; "up" is +Y turned the
  same way, so it never lines up with the view direction. A pan moves the target along the
  camera's own right and up directions by the pointer's movement times the field's height at the
  target (2 × distance × tan 15°) over the view's height in points, which keeps the grabbed point
  (at the target's depth) under the pointer; the target's offset from the center is then shortened to 30 mm if longer.
  The view (`OrbitingMTKView`, an `MTKView`) turns mouse drags into yaw and pitch (0.01 rad a
  point), shift-drags and right-drags into pans (whether a left drag pans is decided when the
  button goes down), and scroll and pinch into zoom. View → Reset View posts a notification;
  the view whose window is the main window sets its camera back to `.back`. `--view` picks the
  `dial`, `back` or `back-flat` preset; `--render` has no pan.
- Offscreen, `renderOffscreen(_:width:height:lighting:antialiasing:history:liveSamplesPerPixel:timingHandler:)` draws into a shared-memory texture,
  with a depth texture that lives only in GPU tile memory. It waits for the GPU (reporting a GPU
  error from any of the frame's command buffers) and returns an `OffscreenImage` (the pixel bytes). That image can write itself as a PNG
  through ImageIO.
- `WatchTime` (Movement module) turns a moment and a time zone into the dial reading: seconds
  since local midnight.

## Files

- `Sources/LepineApp/LepineMain.swift`, `LepineApp.swift`, `MovementView.swift`,
  `MovementScene.swift`, `OrbitCamera.swift`, `RenderCommand.swift`, `WatchClock.swift`,
  `FrameStatistics.swift`, `StatisticsOverlay.swift`, `Aperture.swift`, `Finishes.swift`,
  `AboutPanel.swift`, `FrameRate.swift`, `PresentationDelay.swift`, `FrameCheck.swift`,
  `ViewSettings.swift`, `MacReadings.swift`, `PowerReport.swift`, `PathBudget.swift`
  ([Performance](performance.md)); the control channel's
  files: [control-channel.md](control-channel.md)
- `scripts/make-app.sh`, `scripts/make-icon.swift`
- `Sources/Renderer/FrameRenderer.swift`, `Shaders.metal`, `Camera.swift`, `RenderScene.swift`,
  `GPUMesh.swift`, `OffscreenImage.swift`; materials and the studio:
  [Materials and lighting](materials-and-lighting.md)
- `Sources/Movement/WatchTime.swift`
- `Tests/RendererTests/OffscreenImageTests.swift`, `Tests/MovementTests/WatchTimeTests.swift`,
  `Tests/AppTests/ReferenceImageTests.swift`, `Tests/AppTests/RenderCommandTests.swift`,
  `Tests/AppTests/FrameStatisticsTests.swift`, `Tests/AppTests/AboutPanelTests.swift`,
  `Tests/AppTests/FrameCheckTests.swift`, `Tests/AppTests/PresentationDelayTests.swift`,
  `Tests/AppTests/OrbitCameraTests.swift`, `Tests/AppTests/MovementSceneTests.swift`,
  `Tests/AppTests/WatchClockTests.swift`, `Tests/AppTests/MacReadingsTests.swift`

## How it was checked

- `OffscreenImageTests`: a frame has the requested size; the background comes out within 1 of its
  stored sRGB value (the linear-to-sRGB round trip); a small slab in front of the camera is drawn
  lit in the middle of the frame while the corners stay background.
- `ReferenceImageTests`: the whole scene, built by `MovementScene` and rendered by
  `RenderCommand.render` exactly as `--render` does, matches stored images
  ([Dial](dial.md), [Frame](frame.md), [Ray tracing](ray-tracing.md)). `RenderCommandTests`:
  `--dial`, `--view`, `--frame`, `--ray-tracing`, `--denoiser`, `--ambient-occlusion`,
  `--finishes`, `--samples`, `--antialiasing`, `--depth-of-field`, `--reflections`,
  `--lamp-shadows` and `--light-turn` parsing.
- `FrameStatisticsTests`: 60 frames at 120 a second give one summary of 120 fps, and the next
  period counts afresh; the mean and slowest GPU time of a period, not carried into the next;
  `reset()` and a 10-second gap in drawing start the count again; the mailbox hands each timing
  over once; failed frames and dropped paths add up from the start; the overlay names the paths
  when ray-traced.
- `MacReadingsTests` (step 14a-3): energy in J, mJ, uJ and nJ becomes watts, an unknown unit
  none; the clock weights each working state's frequency by its time, leaving out OFF and IDLE,
  and gives none when the GPU never worked or the states don't match the table; the table reads
  every other number as hertz; the app's CPU share, and none after a gap; the overlay shows "–"
  for a missing reading and `stats` leaves it out; and on the Mac running the tests, IOReport
  opens, finds the GPU's energy channel and frequency table, and IOKit gives the busy share.
- `FrameCheckTests`: frames on every refresh miss none; a gap counts the refreshes it spans
  (two intervals, one missed), a wobble of under a millisecond doesn't; presentations arriving
  out of order are sorted first; frames never shown are counted apart, and a failed render's
  dropped drawable not at all; pose error signed in the mean and by size in the worst; the reply
  line; GPU times and preparation summed; pass times averaged over the frames that ran them and
  listed in frame order; results arriving after recording stops still count; failed frames and dropped paths counted.
  `PresentationDelayTests`: the first frame taken whole, one odd frame moving it a tenth of
  the way, frames never shown, early or stalled ignored, `reset()`.
- `build/Lepine.app --control`, `frames` over the socket at 2032 × 1202 and full screen at
  4112 × 2580, ray-traced (one-off, step 11a):
  - Before the delay was learned: every frame at 120 fps reached the screen 25.0 ms (three
    refreshes) after its target, steady to 0.01 ms; at 30 fps 0 ms; at 60 fps on the 120 Hz
    screen, frames came 0 or 25 ms late, unevenly (31 missed in 5 s), until paced.
  - After: mean pose error within ±0.6 ms at every rate. Missed refreshes: 120 fps in a
    window 1 to 18 per 20–30 s run (under 1%), full screen 0 to 2 per 10–30 s; 60 fps in a
    window 0 to 2 per 10 s, full screen 0 to 29 per 10–15 s; 30 fps none in five runs.
  - The frames drawn matched each rate (about 1220, 635 and 310 in 10 s), and the hands in a
    screenshot from the dial side matched the `time` reply.
- The menus (one-off, step 14a-2): with desktop control on `build/Lepine.app`, each menu
  listed the items in the table above; Time → Paused, Lighting → Ray Tracing → Off, Movement →
  Dial → Full, View → Show Statistics and Time → Faster changed what `get speed`,
  `get ray-tracing`, `get dial` and `get statistics` answered over the control channel, and
  the title read "Lepine — Paused"; Lighting → Denoiser was greyed out with ray tracing off.
- The Mac's readings (one-off, step 14a-3), `build/Lepine.app --control` at 4080 × 2422 on the
  M4 Max: at 30 fps with one path, `stats` gave 36–49% busy, 1.1–1.5 GHz, 3.5–8 W; at 120 fps
  with Fill the GPU, 98–99% busy, 1578 MHz, 48–52 W, 1883 MB of GPU memory, app CPU 22–24%. A
  window capture showed both new lines in the overlay. The watts and clock were compared with
  the `powermetrics` figures [performance.md](performance.md) records for the same mode (43–51 W,
  1578 MHz, 0.1% idle), not with a `powermetrics` run at the same moment (owner, 2026-12-07:
  both read the same counters).
- The statistics overlay: window captures at 4080 × 2422 showed it in the bottom left corner,
  readable over the dark background, with ambient occlusion (114 fps, GPU 3.1 ms, slowest
  3.3 ms) and ray-traced with accumulation (120 fps, GPU 6.3 ms, slowest 6.8 ms), the setting
  turned on with `defaults write` (one-off, 2026-12-05). The menu item itself was tried by hand.
- `AboutPanelTests`: every link written in the credits' Markdown arrives as a clickable link
  (none left as raw Markdown), and the paragraphs stay apart.
- `build/Lepine.app` opened through desktop control: Lepine → About Lepine showed the icon,
  "Version 1.0", the credits with two links visible and the license line, readable in dark mode;
  View → Enter Full Screen filled the screen with the movement drawing; the Info.plist's
  version read 1.0 (one-off, step 8b).
- `scripts/make-release.sh v1.0`: Apple accepted the upload with no issues; the zip, unzipped
  and marked as downloaded (a quarantine flag), passed `stapler validate` and `spctl` ("Notarized
  Developer ID"), read version 1.0 and rendered the dial side (one-off, 2026-12-06).
- `OrbitCameraTests`: a pan of 120 by −45 points moves a point at the target by that much on a
  1280 × 800 screen (within 0.01 point) from the back, the dial and two other views 30 to
  200 mm away; fifty large pans stop exactly 30 mm from the center and a pan back comes inside;
  after a pan, orbiting and zooming keep the camera looking at the panned point at its distance;
  the presets look at the center and a view with no height doesn't pan. With the pan's sign
  reversed, `panningFollowsThePointer` failed (one-off, step 9).
- `build/Lepine.app` through desktop control: a plain drag still orbits; View → Reset View and
  ⌘0 brought back the starting view, ⌘0 also with the About panel in front (one-off, step 9).
- Shift-drag and right-drag panning in `build/Lepine.app`, tried by hand: it worked as
  described (one-off, step 9).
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

- Frame rate in the window: no automated test runs the window; `frames` and View → Show
  Statistics measure it by hand.
- Whether the balance now looks smoother: judged by eye, not by Claude.
- A screen set to a fixed lower refresh rate, an external display, and moving the window
  between screens while it draws.
- The Mac's readings on any chip but the M4 Max: the M4 Pro (`docs/plan.md`, step 14a's
  target) and M3 have different clock tables and may name their states differently. The clock
  shows "–" when the number of working states and of table frequencies differ; if they differ
  in another way with the same count, it would show a wrong number.
- `--render`'s file name, `--size` and `--time` parsing have no test (`RenderCommandTests`
  covers the other options).
- Drag, shift-drag, right-drag, scroll and pinch in the window have no test: they are tried by
  hand, or through desktop control on `build/Lepine.app`. The desktop-control tool's drags
  carry no Shift and it has no right-button drag, so the pan in the window was tried by hand
  only (`OrbitCameraTests` covers the camera's side).

## Known limits

- `build/Lepine.app` is signed ad hoc, for the Mac that built it: not notarized, so macOS on
  another Mac blocks it by default. A release's zip, made by `scripts/make-release.sh`, is
  signed with a Developer ID and notarized. Run from `swift run` there is no bundle, so no icon.
- The About panel's credits are a short version of the README's; a new outside source must be
  added to both by hand (`ASSETS.md` lists them all).
- On macOS 26 and later the system draws its own rim round the icon; whether a future macOS
  puts it on a gray tile (as it does with icons off Apple's grid) can only be seen by looking.
- Errors while drawing a window frame go only to the system log. A frame that failed on the GPU
  is counted only while the window measures (with `--control` or the statistics overlay:
  `failed` in `stats` and `frames`, [control-channel.md](control-channel.md)), and logged then
  or while Fill the GPU chooses the paths (the default when ray-traced); otherwise only Metal's
  own log has it.
- The Mac's watts, clock and CPU are half a second behind the frame rate and GPU times beside
  them, and
  the GPU busy share, clock and watts are the whole GPU's, so another app's GPU work shows in
  them. The GPU memory is what Lepine allocated through Metal, not the system's whole use.
- The statistics' GPU times arrive a frame or two after their frames, so each half second's
  numbers are the times that arrived in it, not exactly its frames'.
- Zoomed in closer than about 45 mm, panning to the 30 mm limit can take the whole movement
  out of view (at 25 mm the view is about 13 mm tall); zooming out or View → Reset View brings
  it back.
- At 60 fps full screen, up to 3% of refreshes were missed in a run (above). The GPU's
  slowest frames then took 16–17 ms, at or past the 16.7 ms a frame has. Its reported time a
  frame rises as the frame rate falls (about 4.7 ms at 120 fps, 9.3 at 60, 11 at 30, in a
  window) because macOS lowers the GPU's clock when there is less to do: measured in step
  11b-2 ([performance.md](performance.md)).
- The GPU time a frame can be more than the frame's interval while every refresh is met (8.4 ms
  mean at 120 fps full screen in step 11a; 7.43 ms in step 11b-2): it adds up each command buffer's own start-to-end time
  (`FrameRenderer.gpuTime(of:)`), and a buffer's span also covers time it waits behind other
  work. The passes' own times (`frames`' `passes`, which `xctrace` confirmed in step 11b-2) are
  the GPU's work.
- The presentation delay is learned, not known ahead: for about 10 frames after a frame-rate
  change, and after a stall, poses can be up to a few refreshes off (worst 33 ms seen just
  after a switch).

## Decisions

- **Render targets use `bgra8Unorm_srgb`.** The GPU works in linear color, as lighting needs,
  and converts to sRGB on write (the lighting itself is drawn first into a half-float image and
  tone-mapped: [Materials and lighting](materials-and-lighting.md)). So the background is stored as sRGB bytes and
  converted to linear for the clear color (step 1).
- **`MTKView` for the window,** rather than a hand-made `CAMetalLayer`: it handles the drawable
  and resizing (step 1). It is paused and drawn from a display link of the window's own, whose
  target time says when a frame will be seen (step 11a; MTKView's timer doesn't say).
- **Posed for the measured presentation delay, not for the link's target alone:** frames in a
  window at 120 fps reached the screen 25 ms after the target (step 11a). Rejected: the delay
  as a constant (it was 0 at 30 fps).
- **`present(_:afterMinimumDuration:)` only below the screen's rate:** it evened out 60 fps on
  a 120 Hz screen; at the screen's own rate a minimum gap would only make frames miss (step 11a).
- **Menus by what they change** (owner agreed, 2026-12-07; step 14a-2): View, Movement,
  Lighting, Image, Time and Performance, in place of one long View menu. The speeds sit in the
  Time menu itself, not a submenu. The settings' saved keys (`ViewSettings`, named for the old
  menu) and the control channel's option names stayed as they were, so saved choices and
  scripts carry over. Movement is where the calibre choice will go.
- **The Mac's readings without `sudo`** (owner agreed, 2026-12-07; step 14a-3): IOKit and
  Metal for the busy share and memory, IOReport (private, opened at run time, "–" if it can't be
  read) for the GPU's watts and clock. No CPU watts (owner, 2026-12-07): IOReport's CPU energy
  channels read 0 on macOS 27 without an Apple entitlement, and the ways round it (macmon's
  per-chip CLPC keys, PMP's power histograms) are per-chip guesses or rough estimates. No
  temperatures (owner, 2026-12-07): the SMC's sensor keys differ from chip to chip. `powermetrics`
  stays the reference in `scripts/measure-performance.py`.
- **Performance → Frame Rate offers 30** for fun and low power (owner, 2026-12-06). Since step 12b a
  lower rate saves power only with Performance → Ray Tracing Paths → One a Frame: with Fill the GPU
  (the default) it leaves room for more paths a pixel instead (owner, 2026-12-06: fill at every
  rate, the toggle being the way to save power).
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
- **Orbit camera starting round the movement's center, (0, 0, −1)** (panning moves it, below),
  at the back tilted 35°, so
  the train side and the wheels' thickness show; 30° field of view, 80 mm away, so the whole
  Ø 36.6 mm movement (ETA) will fit. The dial preset looks straight on, as a watch is
  photographed, so the time reads plainly (step 2; moved back in step 3; orbit in step 4a).
- **Panning moves the orbit target, following the pointer, within 30 mm of the center**
  (step 9): orbit and zoom then work round what was panned to, and depth of field focuses there.
  The 30 mm keeps part of the Ø 36.6 mm movement in view from about 45 mm out (the start is
  80 mm), and lets its edge be panned to the middle. Shift-drag as well as right-drag,
  because a right-button drag is awkward on a trackpad. Reset View reaches the window through a
  notification, as a SwiftUI menu command can't reach an AppKit view directly.
- **Yaw and pitch, pitch stopped at ±90°,** so dragging up and down never flips the picture
  over; zoom kept between 25 mm (the nearest part stays well in front of the 1 mm near plane)
  and 250 mm (step 4a).
- **A script-made bundle, not an Xcode project** (`scripts/make-app.sh`, step 7d-2; version and
  icon step 8b): the package stays the one build description. When run without a bundle
  (`swift run`), the app sets itself to a regular app (Dock icon, window in front) at launch
  (step 1).
- **The standard About panel** (`orderFrontStandardAboutPanel`), given its name, version and
  credits explicitly so it reads the same without a bundle; not a SwiftUI window of our own
  (step 8b).
- **The icon is rendered by the app, not drawn by hand or committed:** it always shows the
  movement as the app draws it, and needs no outside artwork. Dial side, ring dial, 10:08:30:
  the hands apart, the gilt motion works in the open center (step 8b).
- **`WatchTime` is built from the wall-clock offset,** not from time elapsed since midnight, so
  the dial follows daylight-saving changes (step 1).

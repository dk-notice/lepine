# Testing

## Running them

`scripts/test.sh` (all), with a suite or a single test as the argument; its header gives the
forms. The full log is `build/test.log`. How to write one: `docs/howto.md`, "Writing a test".

SwiftPM runs each test target as a separate run; `scripts/test.sh` adds up all of them.

A full run (no arguments) that passes with nothing uncommitted or untracked records the commit in
`build/tests-passed`, which merging into and pushing `main` need (`docs/howto.md`, "Guards"), and
the tests' own time, without the build, in `build/test-times.log`. `scripts/check-tests.py` fails a
branch where a test disappeared since `main`, or a file gained a `.disabled(` or `withKnownIssue`
marker, unless it is named under "Removed with the owner's OK" below, or listed under "Renamed"
with its new name.

Tests run one at a time (`swift test --no-parallel`). Run in parallel, suites shared the GPU and
slowed each other's passes: `PassTimerTests.aRenderPassIsTimedByItsStages` saw tone mapping take
35 to 650 µs instead of about 9 and failed in 5 of 30 full runs; one at a time, 0 of 30, tone
mapping 7 to 13 µs (2026-12-07). The cost: about 19 s a full run against 13 (before `RepeatedRenderTests`). A busy GPU outside
the tests (a Lepine window left open fills it by default) still slows the passes, so close the app
before a full run.

Each run starts with a conditions line, also the first line of `build/test.log`, for example
`Conditions: AC Power; other GPU programs or test runs: none; up 6 h, GPU restarts since: 0`. It
gives the power source, any other Lepine, `xctest` or `swiftpm-testing-helper` process running,
the hours since the Mac started and the GPU restarts macOS has recorded since, so a GPU failure
can be set against what else was on the Mac ([gpu-failures.md](features/gpu-failures.md), "Cause"). It sees only
processes by those names: another project's app or a game using the GPU isn't listed.

A run holds a lock (`/tmp/gpu-test-run.lock`) until it ends: a second run, from this project or
another using the same lines, waits for it. `scripts/test.sh --validate` runs with Metal's API
and shader validation and counts its reports; `scripts/soak.sh` repeats a suite or the full run
and counts the failed runs ([gpu-failures.md](features/gpu-failures.md)).

Tests are built optimized, with asserts kept: about 33 seconds for a full run with nothing to rebuild
(`RepeatedRenderTests` takes 13.5 of them; measured 2026-12-11).
`scripts/test.sh --debug` builds without optimization (about five minutes), for a crash report
that points at the exact line.

`scripts/test.sh --no-gpu` skips the suites in `scripts/gpu-tests.txt` (those that render
through Metal 3) and names them in its summary. Only for a machine without a real GPU; on the
Mac, run plain `scripts/test.sh`.

## No CI

There is no CI (owner, 2026-12-05): every session runs `scripts/test.sh` and
`scripts/check-docs.py` on the Mac before merging. Why: GitHub's Macs are slow, virtual and have
no real GPU, so a CI run (step 6b-2 until then) left out the GPU suites and took over 4 minutes,
and steps waited for it.

What CI showed while it ran: GitHub's virtual GPU doesn't support Metal 3 (all three
`OffscreenImageTests` failed with "This Mac's GPU doesn't support Metal 3"), so nothing that
draws can run there.

Decision: GPU suites are skipped by a written list, not by detecting a GPU at run time: a test
that silently skips itself on the Mac would hide a broken renderer (step 6b-2).

## Kinds of test

By the step that added them (`docs/finished.md`):

- **Kinematics** (Movement, from step 1): the angle of each part at a given time. Gear ratios,
  one turn per hour for the center wheel and per minute for the fourth wheel, hand angles at
  fixed times and time zones, beats per second. Exact, fast, no GPU.
- **Layout** (Movement and Geometry): from step 3, meshing wheels sit the sum of their pitch radii
  apart, their teeth don't overlap, and other parts keep clear; from step 6, arbors line up with
  their holes in the plate and bridges and the frame doesn't overlap moving parts; from step 6b,
  each jeweled arbor turns in a jewel at each end and the jewels, settings and screws sit in
  empty holes.
- **Geometry** (Geometry, from step 2): meshes have no gaps or bad values, the right tooth count,
  and the right size.
- **Rendering** (Renderer, from step 1): offscreen frames have the expected size; from step 7a,
  materials and the studio light behave as light does; from step 7b-1, ray-traced shadows and
  reflections appear, and match the studio light where nothing is in the way.
- **Reference images** (App, from step 4b): the whole scene at fixed times and camera angles,
  compared with stored images within a tolerance (`docs/howto.md`, "Writing a test").

## What each area's tests cover

- **Movement:** `WatchTimeTests`: the dial reading from a moment and a time zone (wall-clock
  time, midnight, two time zones, the day clocks go forward, wrapping into one day).
  `GoingTrainTests`: the train's timing (6 beats a second, center wheel once an hour, fourth
  wheel once a minute, 1° a beat, still between beats), directions, angles at a chosen time,
  meshing axes the sum of their pitch radii apart (motion works too), pitch radius = module ×
  teeth / 2, the escape wheel half a tooth a beat (15 teeth, 30 beats a turn), a whole number
  of turns a day for every arbor but the barrel, each toothed part and hand as thick as its
  place on the arbor. `MotionWorksTests`: the hour wheel once in 12 hours, the minute wheel once in 3,
  the hour wheel on the center axis. `HandTests`: hand angles at midnight, noon, 10:08:30, 3:00
  and 18:45, across a time-zone change, the hour and minute hands apart in height, each hand
  mounted to point at 12. `EscapementTests`: the balance's swing (6 passes through center a
  second, 280°), the train and fork moving only within ±22° of center, each beat ending exactly
  on a whole beat without a jump, the wheel resting on a locking face at each banking, the fork's
  bankings by beat, recoil and overshoot within bounds. `BalanceTests`: the impulse pin puts the
  fork on each banking at ±22° and sits in the notch through the lift; the hairspring held at
  the collet and the stud, its coils breathing without touching, the nearest of its shapes
  chosen. `FrameFittingTests`: 17 jewels (14 in the frame, the impulse pin and two pallet
  stones), a hole jewel below and above each jeweled arbor with the arbor clear of its hole, the
  balance's cap jewels just beyond its pivots, no plate, bridge or fitting reaching into a
  jewel, setting, screw, winding-works or regulator part, each screw head resting on its bridge.
  `WindingWorksTests`: the crown wheel's teeth in the ratchet's gaps and the click's finger in
  one, each 0.01 mm clear, and each wheel held by one screw on its axis. `RegulatorTests`: the regulator pins either side of the hairspring at
  every shape drawn, without touching it, and its end in the stud. `CalibreTests`: the 6497's
  parts placed through the tree of frames where its arbors put them, the pose following the
  train and escapement, every arbor with a frame, a child frame carried round by a turning
  parent, a tilted frame turning about its own axis. The other Movement suites still test the
  6497 through its pre-calibre names (`Watch`, `GoingTrain`, …).
- **Geometry:** `WheelShapeTests`: for every wheel and pinion of the movement, the mesh is closed,
  has no bad values or slivers, holds its outline's area × thickness, has one tip per tooth and
  reaches from its root circle to its tips; the center wheel's ogive rises about 1.22 modules above
  the pitch circle and the third pinion's leaf about half a module; a pinion with no spokes or hole is solid;
  all but the escape wheel's club teeth sit on their
  pitch circle. `EscapementClearanceTests`: through two beats, no part of the pallet fork cuts into
  the escape wheel or arbor (true outlines); at rest the locking stone holds a tooth and the
  other stands clear; the fork's pieces are closed solids. `BalanceClearanceTests`: through a
  whole swing no part of the balance cuts into the fork (true outlines), the guard pin stands
  close to the safety roller at each banking, nothing else reaches into the hairspring, and the
  balance's pieces and the hairspring are closed solids. `FlatOutlines.swift` holds the outline
  checks the clearance suites share. `TrainClearanceTests`: meshing teeth never overlap while turning and
  do reach into each other's gaps; parts of different arbors that don't mesh stay apart, and
  parts on one axis fit inside each other's holes (the fork against the escape arbor and the
  balance is left to `EscapementClearanceTests` and `BalanceClearanceTests`). `HandShapeTests`: each hand's mesh is closed
  and holds its outline's area × thickness; its tip is at its length, its outline symmetric,
  its ring and hub holes there; at 10:08:30 each hand's tip, placed by the calibre, is at the
  right clock position seen from the dial.
  `TurnedShapeTests`: every jewel, turned, is one closed surface holding its rings' volume, its
  surface only what shows (no face inside, where stacked slabs would leave one).
  `DialShapeTests`: the "none" style has no plate, the ring and full plates are closed and hold their volume, every printing
  piece is closed, parts at the dial's heights pass through holes, printing sits on the plate,
  numerals stand at their hours and read the right way round from the dial. `LetteringTests`:
  the font is installed, cap height, centering, holes in "10" and "8".
  `FrameClearanceTests`: every turning part (as the disc it sweeps) and the hairspring (but for
  the stud and pins that hold it) clear the plate, bridges and everything set in them, the fork clears them across its swing by true outlines, each arbor turning
  in jewels has a hole in a slab below and one above, the frame's diameter and height against
  ETA's, and every slab is a closed solid following its region. `RegionContourTests`: a traced
  region's loops (outer and hole) each start at their lowest point, so tracing gives the same
  outlines on every run.
  `ExtrusionTests`: known shapes (a square with a hole, an L, two holes bridged through the same
  point) triangulate to their exact area and extrude into closed slabs. Shared checks are in
  `MeshChecks.swift`.
- **Renderer:** `OffscreenImageTests`: an offscreen frame has the requested size and the
  background's sRGB color; a mesh in view is drawn lit and the corners stay background.
  A scene with an impossible material is refused (`MaterialCheckTests`: each impossible
  value is caught, typical materials pass). `GPUMeshTests`: uploading refuses a mesh with a normal missing, an index past its last
  vertex, or a stray index.
  `MaterialTests`: a rough surface blurs the studio, a metal tints its reflections and a
  non-metal doesn't, the diffuse light's nine terms match a direct sum over the studio, the
  studio image is the right way up and keeps its bright lamps. `RayTracingTests`: with nothing
  in the way the ray-traced image equals the studio-lit one; a roof shadows the floor beneath
  it; a polished floor reflects a red block beside it; an empty scene ray-traces to background;
  a 2000-sample still (more than a queue's 64 command buffers) finishes; finished floors match
  too, seen straight down and from 45°. `FinishTests`: Côtes de Genève stripes repeat every
  2 mm and perlage every 0.7 mm, circular graining varies round its center where a plain floor
  doesn't, and a part's sides stay plain. `BluedSteelTests`: blued steel against plain steel is
  deep blue face on and gains red at 80°, and no film is plain steel; blued floors also match
  ray-traced in `RayTracingTests`. `RubyRefractionTests`: ruby shows the floor beneath it where
  an opaque slab hides it, a thicker slab is darker and redder, the glow adds red, a 45° prism
  reflects totally inside, a disc turned as two rings renders as one turned as one ring, and accumulated window frames come close to a many-sample still.
  `LiveRayTracingTests`: window frames: an accumulated lone floor equals the studio-lit one from
  the first frame; after 32 frames accumulation and MetalFX come within 6 levels of a
  1024-sample still under a roof, raw doesn't; a shadow sliding with its floor leaves no trail;
  the background keeps its color; the history starts again after a change; MetalFX waits for a
  resize to settle; the jitter stays in the pixel; a raw frame at 4 paths a pixel comes closer
  to the still than at 1; still parts keep sharpening past 32 frames, and a turning part's
  shadow, a moving camera, a changed material or a turning studio keep the history as short as
  with long averaging off (steps 14b-2 and 15). `MovementSceneTests.movingPartsOnlyTurnAboutTheirOwnAxes`: every
  moving part of the 6497 only turns about its own Z axis, as the swept cylinders need. `ScaledRayTracingTests` (step 14a): window frames traced at a half and a
  third and enlarged by MetalFX come about as close to a 1024-sample still as full-size ones,
  with and without depth of field; the background keeps its color; a new scale starts the history
  again; the traced size never asks MetalFX for more than 3×; a window makes its scalers in the
  background; after a frame fails on the GPU, the next gets a new scaler. `PassTimerTests`: a ray-traced window frame times each of its passes
  (acceleration structure, surfaces, tracing, accumulation, antialiasing, depth of field, tone
  mapping), each inside the frame's GPU time, and a studio-lit one its own passes; a render pass
  is timed by its stages (tone mapping under the tracing). `AntialiasingTests`: a slanted slab's edges,
  supersampled in a still (studio-lit and ray-traced) and antialiased over 32 window frames
  (studio-lit, with ambient occlusion, ray-traced with accumulation), come close to a 4 × 4
  supersampled truth, against jagged frames; a slab sliding 1.5 pixels a frame leaves no trail;
  a curved polished cylinder ray-traced matches the studio light; the still points cover the
  pixel. `DepthOfFieldTests`: slabs out of focus blur their edges over the width a thin lens
  predicts (studio-lit and ray-traced stills, ray-traced window frames), a slab in focus stays
  sharp, a sharp part keeps its outline against a blurred one behind, and a blurred part in front
  veils a sharp one behind as a disc's segment does. `AmbientOcclusionTests`: a lone floor keeps
  the plain studio light with occlusion; beside a wall the floor darkens at least half as much as
  ray-traced, while the floor far away and the wall's top don't; beside a thin raised plate a
  floor (matte, mirror, polished) darkens at most 5 points more than ray-traced, so no halos; a mirror beside
  a dark wall goes dark where it reflects the wall. `SampleSequenceTests`: the
  tracer's R2 sample points stay spread far into a window's run (path numbers past 2^24).
  `RepeatedRenderTests`: a supersampled ray-traced still rendered 1000 times comes out the same
  to the byte every time, with no GPU failure (a still once lost a batch's hits or hung the GPU
  when its surface pass overlapped the tracing); a failure lists each kind with its count.
  `GPUFailureTests`: a failed command buffer's error in words (Metal's codes named, another
  error's own words kept) and the renderer's command buffers asking for each encoder's state.
  `LayoutCheckTests`: each
  struct Swift fills in for the shaders has the same size and field offsets on both sides (read
  from the shaders by their `layoutOf…` kernels), and the constants the shaders copy from Swift
  (`steelUnderFilm`, the finish codes, `opaqueParts`, the shadow lights' count) are equal; the texture and buffer indices
  and the G-buffer's order are still matched by hand. `FrameHistoryTests`: a window's history
  is kept for the same items and starts again when the list is reordered or an item swapped,
  or the lighting's effects (reflections, lamp shadows) change.
  `LampShadowTests`: the studio's lamps are its brightest pixels, under a fifth of its light,
  picked by a running sum that rises to 1; with the lamps' shadow rays a post's shadow on a matte
  floor is at least 3 levels darker on the side away from the brightest lamp than without them; a closed gap
  is no lighter with them (and as dark on metal); Lighting → Ray Tracing → Shadows shows no reflected
  part.
  `ShadowLightTests`: without ray tracing the softbox and two lamps cast shadows; they are split
  off as three lights of the expected size and place, each pixel over the threshold and the
  studio's own, and the softbox gives over half the light of a surface facing it.
  `ShadowMapTests`: an open floor keeps its light with cast shadows; a post's lamp shadow lands
  where the ray tracing's does, at full depth at least as dark and no more than twice, at the
  default strength (0.4) about that share; the softbox's shadow on a matte floor is deep, and
  still plain at the default; a polished floor is shadowed only in its highlight, as ray-traced
  (at full depth); a clear post casts none ([Cast shadows](features/cast-shadows.md)).
  `StudioTurnTests` (step 15): a scene, its camera and the studio turned together about the
  movement's axis give the same picture, with and without ray tracing, and the studio turned
  alone moves the light ([Moving light](features/moving-light.md)).
  `AccumulationTests`: the accumulation kernel, run on hand-made images, keeps a planted
  not-a-number or infinity out of its mean: a bad sample on a pixel's first frame doesn't spread
  to its neighbors, a bad sample with history leaves the mean as it was, and a bad history pixel
  is gone a frame later (motion 0 and half a pixel).
- **App:** `ReferenceImageTests`: the scene at 10:08:30, ray-traced, from the dial side with each
  dial style and from the back with and without the frame, and the back without ray tracing,
  with ambient occlusion and without (both with cast shadows), rendered as `--render` does, against
  `Tests/AppTests/References/`. `MovementSceneTests`: every drawn part sits where
  `Calibre.transform` puts it (within 1e-4, at a whole second and inside a beat), and each item
  keeps its identity when other parts are hidden or the hairspring changes shape.
  `BadPathTests`: 48 live ray-traced frames of the whole movement from each of five views, 1/120 s
  of watch time apart (about two beats in all), drop no path as not finite (`FrameTiming.badPaths`).
  `RenderCommandTests`: `--dial`, `--view`, `--frame`, `--ray-tracing`, `--denoiser`, `--ambient-occlusion`, `--samples`, `--finishes`, `--antialiasing`, `--depth-of-field`, `--reflections`, `--lamp-shadows` and `--light-turn` parsing. `VideoCommandTests`: `--video`'s defaults and refusals, `--render`'s options reaching the movie's picture options, each frame's moment (slow, past midnight, paused) and the orbit's camera. `MovieTests` (GPU): a movie in each codec holds every frame for its length, a decoded frame matches the still of its moment with no shift lighter or darker (the color tags), and a cancelled movie leaves an earlier file alone. `VideoExportChoicesTests`: File → Export Video…'s choices made into a movie from the window's picture (its time, camera, settings and speed; ray-traced or the window's light), the same movie `--video` makes from the same options, typed lengths and turns out of range refused, every offered size, rate and format accepted, and the estimate's arithmetic (the line through two trial frames, frames drawn, the wording). `VideoExportTests` (GPU): an export runs to the end and refuses a second at the same time, a cancelled one keeps no file, and trial frames time a ray-traced still above a studio-lit frame. `ControlCommandTests` reads `video`, `video status` and `video cancel`. `GPURetryTests`: a still or video frame that fails on the GPU is drawn again up to twice, with the queue emptied before each try, and other errors aren't retried (a stand-in drawing throws Metal's failure). `MovingLightTests`: Lighting → Moving Light's turn,
  0 while off, once a minute from when it was switched on, starting again after off. `FinishAssignmentTests`: which part
  gets which finish, each switched off alone, with none every material plain, graining only on the toothed gilt
  wheels and the winding wheels, and which parts are blued. `WatchClockTests`: real time shows the local time, slow and fast motion run at their speed from
  when it was chosen (×3600 past midnight), real time again shows the real time, stopped holds
  the time shown, and Time → Faster and Slower step through every speed in order. `FrameStatisticsTests`: the statistics
  overlay's frames per second and mean and slowest GPU time each half second, and starting
  again after a pause, the GPU times passed over from Metal, each once, and failed frames and
  dropped paths added up since the start, and the overlay naming the paths a pixel only when
  ray tracing. `MacReadingsTests` (step 14a-3): the statistics' readings from the Mac: energy
  units to watts, the GPU clock weighted by the time in each working state (OFF and IDLE left
  out), the frequency table, the app's CPU share (none after a gap), "–" for a missing reading;
  and, live on the Mac running the tests, that IOReport opens and gives the GPU's watts and
  frequency table and IOKit the busy share (a macOS update that moves them fails it; the clock
  is checked only when the GPU worked, the CPU share and memory not live). `PathBudgetTests` (step 12b): fed made-up GPU times, Performance → Ray Tracing Paths'
  budget starts at one path, adds paths while frames take under 80% of their time and holds
  below 92%, stays at one when one fills the frame, never passes 16, comes down when frames run
  long (on the mean, or two frames past the frame's time, while a lone slow frame is let pass),
  doesn't swing between two counts, drops to one after a failed frame and holds there
  through a restart, stays at one while frames at one path run long, and starts again
  for a new frame rate or window size but not for the display link's small wobble.
  `ResolutionBudgetTests` (step 14a): fed made-up GPU times, with frames drawn only as fast as
  that GPU finishes them, Performance → Resolution Scaling → Dynamic stays at full size at 88% of the
  rate, scales at half the rate and settles where the rate holds, never goes below half, doesn't
  scale while paths can still go or when the GPU isn't the cause, climbs back to full size,
  doesn't swing, ignores a pause in drawing, goes back to full size when half doesn't hold
  either, and starts again for a new rate or size.
  `AboutPanelTests`:
  every link in the About panel's credits arrives as a link, and the paragraphs stay apart.
  `OrbitCameraTests`: a pan keeps the grabbed point (at the target's depth) under the pointer
  at several views and zooms, stops 30 mm from the center, orbiting and zooming then turn round
  the panned point, and the presets look at the center. `ControlCommandTests`: the control
  channel's lines read into commands, every listed choice accepted, mistakes refused with a
  message, `time` never showing 60 seconds, `frames` taking 1 to 60 s, `record` and `still`
  read with paths holding spaces and given long enough to answer, `samples` (with `auto`),
  `paths` and `speed stopped`, and every speed's name.
  `FrameCheckTests`: the `frames` check's missed refreshes, frames never shown, pose errors,
  pass times averaged and listed in frame order, failed frames and dropped paths counted, and
  reply from made-up frame times. `PresentationDelayTests`: the learned delay between a frame's target and its time on
  screen. `ControlChannelTests`: over a real socket, one reply
  line per line in order, a last line without a newline answered, the socket owner-only, a
  stale socket replaced and a live one kept, an ordinary file left alone. What the commands do
  in the window is checked by running it ([control-channel.md](features/control-channel.md)). The window, the About panel itself, the
  overlay itself, the menu, the window's mouse input and the rest of `--render`'s options are
  checked by running them ([app-and-render.md](features/app-and-render.md)).
  The stored images are this machine's; another GPU may need them re-made.

## Opt-in tests

Measurements, not run by default (`.enabled(if:)` on an environment variable):

- `RepeatedRenderTests.windowFramesDontFail` (`LEPINE_MEASURE_LIVE=1 scripts/test.sh
  RepeatedRenderTests/windowFramesDontFail`): window frames of a gilt floor under a roof drawn
  back to back, three in flight, counting the frames that fail on the GPU, for the window's GPU
  hangs (`docs/bugs.md`). `LEPINE_MEASURE_FRAMES` (default 5000), `LEPINE_MEASURE_WIDTH` and
  `LEPINE_MEASURE_HEIGHT` (2560 × 1600) change it; about 70 s. Measured 2026-12-07: 0 failed in
  2 × 5000.

## Removed with the owner's OK

Tests removed, and files given a new skip or expected-failure marker, with the owner's agreement.
`scripts/check-tests.py` lets exactly these through, each by a line added on the same branch. E.g.
"- `oldExportTest`: replaced by `exportRoundTrip` (owner, 2026-12-10)".

None yet.

## Renamed

Tests given a new name, one line each: "- `old` -> `new`: why". No OK needed.

None yet.

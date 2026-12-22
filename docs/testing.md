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
Swift compiler warnings fail the build (`-warnings-as-errors`); the Metal compiler's don't. A full
run that passes ends with the tests' time and
the five slowest suites, and warns, without failing, above 60 seconds (recommended, owner OK'd, 2026-12-21:
`docs/howto.md`, "Tests still lean").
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

A line or two a suite; the test names and the code say the rest. What a feature's tests leave out
is in its page's "Known limits" ([features](features/README.md)).

### Movement

The suites test the 6497, most through its pre-calibre names (`Watch`, `GoingTrain`, …). No second
calibre is tested.

- `WatchTimeTests`: the dial's reading from a moment and a time zone, clock changes included.
- `GoingTrainTests`: the train's rates, directions, angles, axis distances and part thicknesses,
  motion works included.
- `MotionWorksTests`: the hour and minute wheels' rates.
- `HandTests`: hand angles at fixed times and time zones; each hand mounted to point at 12.
- `EscapementTests`: the swing, each beat ending exactly on the beat, the wheel resting on a locking
  face, recoil and overshoot within bounds.
- `BalanceTests`: the impulse pin carrying the fork between its bankings; the hairspring's shapes.
- `FrameFittingTests`: 17 jewels, one on each pivot; fittings in empty holes; screw heads resting on
  their bridges.
- `WindingWorksTests`, `RegulatorTests`: the ratchet, crown wheel and click fit together; the
  regulator pins and stud fit the hairspring at every shape drawn.
- `CalibreTests`: parts placed through the tree of frames, turning and tilted frames included.

### Geometry

Shared checks: `MeshChecks.swift` (closed meshes), `FlatOutlines.swift` (true outlines).

- `WheelShapeTests`, `HandShapeTests`, `TurnedShapeTests`, `ExtrusionTests`: closed meshes with the
  right volume and size. Tooth profiles aren't compared with a standard.
- `TrainClearanceTests`, `EscapementClearanceTests`, `BalanceClearanceTests`,
  `FrameClearanceTests`: meshing teeth interlock without overlapping, and no moving part cuts into
  another or into the frame. Plates against bridges isn't checked. A moving part that isn't a
  `TrainPart` is seen only by the tests that name it.
- `DialShapeTests`, `LetteringTests`: the plates and printing are closed, parts at the dial's
  heights pass through holes, numerals stand and read the right way round, the font is installed.
- `RegionContourTests`: tracing a region gives the same outline on every run.

### Renderer

Almost all render small made-up scenes offscreen; the whole movement is drawn by the App's tests.
Texture and buffer indices and the G-buffer's order are matched by hand between Swift and the
shaders, not tested.

- `OffscreenImageTests`, `GPUMeshTests`, `MaterialCheckTests`: a frame's size and background; bad
  meshes and impossible materials refused.
- `MaterialTests`: the studio's blur, metal tint, diffuse light and orientation (the Swift side; the
  shader's diffuse sum isn't tested).
- `RayTracingTests`: ray-traced equals studio-lit where nothing is in the way; shadows and
  reflections appear; long stills finish.
- `LampShadowTests`, `ShadowLightTests`, `ShadowMapTests`: which parts of the studio cast shadows,
  and where and how dark those shadows fall, with and without ray tracing.
- `AmbientOcclusionTests`: open faces keep their light; gaps darken about as ray-traced, no halos.
- `StudioTurnTests`: turning scene, camera and studio together changes nothing, in every lighting.
- `FinishTests`, `BluedSteelTests`, `RubyRefractionTests`: the finishes' patterns, the film's color
  and its shift with angle, light through, inside and out of ruby.
- `AntialiasingTests`, `DepthOfFieldTests`: edges against a supersampled truth, blur against a thin
  lens, no trail behind a moving part.
- `LiveRayTracingTests`, `ScaledRayTracingTests`: a window's run of frames, full-size and enlarged,
  comes close to a many-sample still, and its history restarts or stays short when it must.
- `AccumulationTests`, `FrameHistoryTests`, `SampleSequenceTests`: bad values kept out of the mean,
  when the history restarts, sample points still spread late in a run.
- `RepeatedRenderTests`: a ray-traced still rendered 1,000 times is the same to the byte.
- `PassTimerTests`, `GPUFailureTests`: each pass timed within its frame; a failure described in
  words. A real GPU failure can't be made to happen.
- `LayoutCheckTests`: structs and constants written in both Swift and the shaders match.

### App

The window, menus, mouse and trackpad input, and how the overlay and the About panel look aren't
tested: they are checked by running them ([app-and-render.md](features/app-and-render.md)).

- `ReferenceImageTests`: the whole scene at 10:08:30 against `Tests/AppTests/References/`, from both
  sides, with each dial, frame on and off, and three lightings. The images are from an M4 Max;
  another GPU may need them re-made.
- `MovementSceneTests`, `FinishAssignmentTests`: each part drawn where the calibre puts it, with its
  own identity and finish, and turning only about its own axis.
- `BadPathTests`: live frames of the whole movement drop no ray path as not finite.
- `RenderCommandTests`, `VideoCommandTests`: the command lines' options and refusals. `--render`'s
  file name, `--size` and `--time` aren't covered.
- `MovieTests`, `VideoExportChoicesTests`, `VideoExportTests`: movies hold every frame and match the
  still of the same moment, the sheet makes the movie `--video` makes, export runs, cancels and
  estimates. 4K sizes aren't tried.
- `WatchClockTests`, `MovingLightTests`, `OrbitCameraTests`: the speeds, the turning light, panning
  and presets.
- `PathBudgetTests`, `ResolutionBudgetTests`: how Fill the GPU and Dynamic scaling choose, from
  made-up GPU times.
- `FrameStatisticsTests`, `MacReadingsTests`, `FrameCheckTests`, `PresentationDelayTests`: the
  statistics' and `frames`' arithmetic. `MacReadingsTests` also reads this Mac's GPU, so a macOS
  update that moves those readings fails it.
- `ControlCommandTests`, `ControlChannelTests`: the control channel's commands read and refused, and
  its socket. What a command does in the window isn't tested
  ([control-channel.md](features/control-channel.md)).
- `GPURetryTests`: a failed still or video frame is drawn again (a stand-in throws the failure).
- `AboutPanelTests`: the credits' links and paragraphs.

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

# Finished work

What has been built, batch by batch and step by step. The docs and code comments say "step N";
this is where N is looked up. The detail of a step is in its merge commit
(`git log --grep "Step 7"`) and on its feature page in `docs/features/`. The work still ahead is
in `docs/plan.md`.

## Finished batches

| Batch | Version | Steps | What it gave the owner |
|---|---|---|---|
| Part 1: a first working version | `v1.0` | 0 to 8c | An open ETA 6497 movement keeping real time, viewed from any angle; the done-list is below. Step 8a (smoothness) was skipped (owner, 2026-12-06); step 11a later did its work |
| Camera and performance | `v1.1` | 9 to 12c | Panning, frame rate choices, statistics and measurements, a control channel, and ray tracing that fills the GPU |

An open ETA 6497-style movement that keeps real time, viewed from any angle. Part 1 was done
(tagged `v1.0`) when all of these were met (owner, 2026-12-04):

- Lepine runs as a Mac window app on macOS 27, with full-screen mode.
- It shows an ETA 6497-style movement: going train, escapement and balance, motion works and
  hands, plates and bridges, jewels and winding wheels. One movement only: the ETA 6498 and a
  Movement menu were taken out of Part 1 (owner, 2026-12-05).
- The hands show local time, correct to the second, and stay correct over hours of running.
- Every part turns at its true rate; the balance beats 21,600 times an hour (the 6497-2, owner,
  2026-12-04; was 18,000 for the 6497-1).
- Drag to orbit (dial side and back), scroll to zoom.
- Brass, steel and ruby look convincing full-screen.
- Smooth at 120 Hz on the owner's M4 Max (as measured in step 7d-2; step 8a skipped).
- Tests pass, docs are current, `main` is tagged `v1.0`.

## Finished steps

| Step | What it built |
|---|---|
| 0 | Project set up from the template: architecture, test script, Part 1 plan, asset sources |
| 1 | Skeleton: Swift package with four modules, Metal 4 window, `--render` to PNG, watch time |
| 2 | One gear: renderer moved to Metal 3; ogival wheel teeth, outline triangulation and extrusion; shaded wheel turning once a minute; `--render --time` |
| 3 | Going train: ETA 6497-2 (owner's choice) with published tooth counts and a layout measured from the CAD model (`scripts/measure-cad.py`); pinions and solid discs; angles stepping 6 times a second from the beat count; mesh and clearance tests |
| 4a | Motion works measured from the CAD model (12/36, 10/40: 12:1); Breguet hour and minute hands and a small-seconds needle, 12 at the crown and seconds at 6; drag to orbit, scroll or pinch to zoom; `--render --view dial\|back` |
| 4b | Dial: ring (open center, default), full or none, by View → Dial or `--dial`; Roman numerals from Times New Roman outlines, railway track, small-seconds subdial; a mirrored dial-side light; App test target with reference images at 10:08:30 |
| 5a | Escapement: club-toothed escape wheel and pallet fork with ruby stones; each beat's 8.3 ms lift timed from the balance's swing, the fork blended across, the wheel standing as far on as the stones allow (found from their shapes); stones reset from the CAD model for exact half-tooth steps; `--view back-flat` |
| 5b | Balance and hairspring: 3-armed balance, staff, roller table and impulse pin, safety roller (measured from the CAD model) and the fork's guard pin; the fork driven by the pin (pin at 1.262 mm, fitted to the bankings), horns shaped to the pin's path; a breathing hairspring as 61 prebuilt shapes; slow motion (View → Speed) |
| 6a | Frame: main plate (sinks, recesses, jewel holes), barrel, train-wheel and pallet bridges and the balance cock, drawn as slabs of measured circles, slots and polygons and traced by marching squares; View → Frame and `--frame on\|off` |
| 6b | Jewels and screws: 14 ruby jewels with oil sinks (17 with the impulse pin and pallet stones), Incabloc-style shock settings with cap jewels and lyre springs, 8 slotted screws in sinks (6 chamfered); bridges written as outlines less cuts |
| 6d | Calibre refactor, no visible change: `Calibre.eta6497` from the 6497's numbers; shared `GearTrain`, `LeverEscapement` and `HairspringLayout` rules; arbors as names each calibre lists; parts placed through a tree of frames (`Placement`); every earlier test unchanged and 31 renders byte-identical |
| 6b-2 | CI on GitHub: `.github/workflows/ci.yml` on the `xcode-27` runner runs the build, `scripts/test.sh --no-gpu` (leaving out the suites in `scripts/gpu-tests.txt`) and `scripts/check-docs.py` on every push to `main` and every pull request. Turned off later (owner, 2026-12-05): no CI |
| 6c | Winding works and regulator: ratchet and crown wheels (teeth counted and measured on the CAD model) meshing, click and click spring, their screws, on the barrel bridge; the hairspring's stud on its carrier and the regulator with its index and two pins round the balance's shock setting; all fixed frame parts; wheels as one tooth repeated (`FlatRegion.toothed`) |
| 7a | Materials and studio lighting: Filament's material model (gilt wheels, rhodium plates and bridges, steel, ruby, enamel, blue hands); Poly Haven's "Studio Small 09" (2k, CC0) prefiltered on the GPU for image-based light; a half-float pass tone-mapped with Khronos PBR Neutral; `MaterialTests` |
| 7b-1 | Ray tracing in still images: per-mesh and per-frame acceleration structures, a surface pass (G-buffer) and a compute kernel tracing reflections between parts and shadows of the studio, 256 samples a pixel averaged in `--render`; `--ray-tracing on\|off` and `--samples`; the window keeps the 7a look; `RayTracingTests` |
| 7b-2 | Ray tracing in the window: one path a pixel at full resolution, with motion vectors; temporal accumulation of the difference from the studio-only light (default, owner 2026-12-05), MetalFX's denoiser or none, by View → Denoiser; View → Ray Tracing; `--ray-tracing window`, `--denoiser`, GPU time per frame; `LiveRayTracingTests` |
| 7b-3 | A good-looking picture without ray tracing: screen-space ambient occlusion (SAO at half size, specular occlusion), on with ray tracing off; View → Ambient Occlusion, `--ambient-occlusion`; `--ray-tracing off` prints GPU time; `AmbientOcclusionTests`, `back-ring-occlusion` reference |
| 7c-1 | Machined finishes: Côtes de Genève on the bridges, perlage on the main plate, circular graining on the gilt and winding wheels, as anisotropic grooves worked out per pixel in both lightings; View → Finishes and `--finishes`; `FinishTests`, `FinishAssignmentTests` |
| 7c-2 | Blued steel: screw heads, hands and hairspring under a 60 nm oxide film, thin-film interference (Belcour and Barla, as glTF's iridescence) in both lightings; hands deep blue (owner, 2026-12-06); View → Finishes → Blued Steel, `--finishes bluing`; `BluedSteelTests` |
| 7c-3 | Ruby refraction: ray-traced jewels, pallet stones and impulse pin as clear ruby (Snell's law in, Beer–Lambert absorption, Fresnel reflection inside and out) with an estimated red fluorescence; shadow rays skip clear parts; color matched by eye to Panerai jewels (owner, 2026-12-06); `RubyRefractionTests` |
| 7d-1 | Clean edges: stills supersampled at 16 points a pixel (ray-traced stills a share of paths at each), temporal antialiasing in window frames (jittered camera, history through motion vectors clipped to the neighbors) in every lighting but MetalFX and None, motion vectors from the studio-lit passes, geometric specular antialiasing in both lightings; View → Antialiasing, `--antialiasing`; `AntialiasingTests`; reference images re-made (owner approved, 2026-12-06) |
| 7d-2 | Depth of field: a thin-lens blur from each pixel's depth after the antialiasing, gathered at half size in tiles and blended in by the tone-mapping pass, for every lighting; View → Depth of Field (Off, f/16, f/8, f/4; off by default, owner 2026-12-06), `--depth-of-field`; `DepthOfFieldTests`; 120 Hz check full screen: f/16 and f/8 fit, f/4 doesn't (accepted, owner 2026-12-06); `scripts/make-app.sh` makes `build/Lepine.app` for desktop control |
| 8b | About panel (version, credits with links, license), version 1.0 and an icon rendered from the dial side for `build/Lepine.app` (`scripts/make-icon.swift`), README rewritten for v1.0 with screenshots; full screen checked; `AboutPanelTests` |
| 8c | Batch-end checks (docs read against the code, fresh-eyes code review, `state.md` trimmed, Metal validation, assets); reference images re-approved and ray tracing kept as the window's default (owner, 2026-12-06); `Calibre.init` checks the hairspring's swing; tagged `v1.0` |
| 9 | Panning: shift-drag or right-drag moves the orbit target, the grabbed point following the pointer, within 30 mm of the center; View → Reset View (⌘0); `OrbitCameraTests` |
| 10 | Control channel: `--control` listens on an owner-only Unix socket for text lines: get and set every View option (full screen included), `stats`, `camera`, `reset-view`, `screenshot` of the presented frame, `time`; settings through the menus' user-defaults keys (`ViewSettings`); `ControlCommandTests`, `ControlChannelTests` |
| 11a | Frame rate and frame timing: View → Frame Rate (120 / 60 / 30) and `set frame-rate`; frames drawn from a display link, each posed for its target plus the presentation delay learned from Metal (25 ms at 120 fps in a window), paced below the screen's rate; `frames <seconds>` over the control channel; GPU passes named; `FrameCheckTests`, `PresentationDelayTests` |
| 11b-1 | Measuring tools: each GPU pass timed from the timestamp counters (`PassTimer`; render passes by stage) with the thermal state, in `stats` and `frames`; `record <n> <folder>`, `still <samples> <path>`, `samples`, `speed stopped` over the control channel; `scripts/settling-time.swift`; `PassTimerTests` |
| 11b-2 | Measurements: every mode at 120, 60 and 30 fps and 1, 2 and 4 paths a pixel, full screen, with GPU watts, clock and idle time from `powermetrics`; pass times cross-checked with `xctrace`; settling times within 2.5 levels; `scripts/measure-performance.py`; [performance.md](features/performance.md) |
| 12-1 | Hardening, no visible change: `layoutOf…` kernels and `LayoutCheckTests` compare every Swift–shader struct twin and constant the shaders copy from Swift; one rule for clear parts (`Material.isClear`, the shaders' `isClear`); `DrawItem.identity`, so a window's history restarts when the parts drawn or their order change, not only their count (`FrameHistoryTests`); `MovementSceneTests` checks each drawn part against `Calibre.transform` |
| 12-2 | Jewel surfaces: jewels turned (`FramePart.Turning`, drawn by `TurnedShape`) as one closed surface, so ray-traced rubies have no faces inside them (clearer, deeper red); `Calibre.init` refuses a stacked ruby frame part; `TurnedShapeTests`, `RubyRefractionTests.aClearPartTurnedAsTwoRingsRendersAsOne`; `back-ring` reference re-approved (owner, 2026-12-06) |
| 12-3 | Not-a-number samples: the accumulation keeps infinite and not-a-number values out of its mean (`AccumulationTests`); the tracer refuses untraceable rays and drops bad paths for the studio light, counted (`FrameTiming.badPaths`); `ggxHalfVector`'s sine clamped, the cause of the green patches (`BadPathTests`: 166 dropped paths in 240 frames before, 0 after); `failed` and `bad-paths` in `stats` and `frames` |
| 12b | The best the GPU can do: View → Ray Tracing Paths, Fill the GPU (default) or One a Frame; `PathBudget` adds a path a pixel each second or so while frames take under 80% of their time, takes one away over 92% or on long frames; full screen on the M4 Max it settles on 1, 3 and 8 paths at 120, 60 and 30 fps (41–45 W); paths in the overlay, `stats`, `paths` and `samples auto` over the control channel; `PathBudgetTests`; [performance.md](features/performance.md) |
| 12c | v1.1 batch-end checks: docs read against the code (four agents, then a check of the corrections), `state.md` trimmed, Metal validation, assets; from the fresh-eyes review the tracer's R2 sample points in fixed point (in floats they stood still after about 10 hours of a window's run; `SampleSequenceTests`), Fill the GPU holding at one path on long frames and keeping a failed frame's hold through restarts, ray-tracing images kept for two sizes; version 1.1, tagged `v1.1` and released |
| 13a | The lamps cast shadows: the studio's two bright lamps split off (`StudioLamps`, over 50 times its mean) and shadow rays aimed at them, combined with the blurred studio's lobe by multiple importance sampling, on the visible surface; the rest shadowed as before; View → Ray Tracing (Off, Shadows, Shadows and Reflections) and View → Lamp Shadows, `--reflections`, `--lamp-shadows`, `set reflections`, `set lamp-shadows`; about 2 ms more a frame full screen on an M4 Max; `LampShadowTests`; `back-ring` reference re-approved (owner, 2026-12-07) |
| 13b-1 | Cast shadows without ray tracing: the studio's softbox and two lamps (`ShadowLights`, pixels over 10 times its mean, whole light) each draw a 2048² depth map a frame (`ShadowMaps`, one layered pass); the studio-lit shading takes each light's share away where blocked, with PCSS edges from each light's ellipse, a receiver-plane bias, and reflections shadowed towards the part of the light they show; View → Lamp Shadows and `--lamp-shadows` work without ray tracing; about 1.2 ms a frame full screen on an M4 Max; `ShadowLightTests`, `ShadowMapTests`; `back-ring-studio` and `back-ring-occlusion` references re-approved (owner, 2026-12-07) |
| 13b-2 | GTAO in place of SAO for the picture without ray tracing: two slices a pixel, a 3 mm reach set against ray tracing, samples exactly on their slice, each pixel divided by its open sky; polished reflections darkened by a third slice aimed along the reflection (GTAO's bent-normal cone blackened them beside edges); the dark halos round the balance cock's index and the click gone; 0.4–0.5 ms more a frame at 2560 × 1600 on an M4 Max; `AmbientOcclusionTests.aRaisedThinPlateLeavesNoHaloBesideIt`, `aMirrorDarkensWhereItReflectsAWall`; `back-ring-occlusion` reference re-made |
| 13c | Speed choices (moved forward from "Seeing how it works" at the owner's request, 2026-12-07): View → Speed from 1/1000 to ×3600 and Paused, View → Faster (⌘]) and Slower (⌘[), the speed in the window title, `set speed` taking every choice; a speed change carries on from the frame on screen; `WatchClockTests`, `ControlCommandTests.everySpeedHasItsOwnName` |
| 14a | Resolution scaling: View → Resolution Scaling (Off, Dynamic by default, 50%, 33%); a ray-traced window frame traced smaller and enlarged by MetalFX's temporal scaler (`TemporalScaler`) in place of the temporal antialiasing, the accumulation filling in the background, depth of field from enlarged depths; Dynamic (`ResolutionBudget`) only when frames fall under 75% of the chosen rate with the GPU busy and one path, 100% to 50% in tenths; the window makes scalers in the background; `set scaling`, `scale` in `stats`, the size in the overlay, `--render --scaling`; `ScaledRayTracingTests`, `ResolutionBudgetTests` |
| 14a-2 | Menus split: the one View menu became View (Reset View, Show Statistics, full screen), Movement (Dial, Frame, Finishes), Lighting (Ray Tracing, Lamp Shadows, Ambient Occlusion, Denoiser), Image (Antialiasing, Depth of Field), Time (the speeds inline, Faster, Slower) and Performance (Frame Rate, Ray Tracing Paths, Resolution Scaling); saved settings and control-channel names unchanged; the docs name items by their new menus |
| 14a-3 | More statistics: View → Show Statistics and `stats` add the GPU's busy share (IOKit), clock and watts (IOReport, opened at run time, "–" if unreadable), the GPU memory Lepine holds (Metal) and Lepine's CPU share, none needing `sudo`; no CPU watts or temperatures; `MacReadings`, `PowerReport`, `MacReadingsTests` |
| 14b-1 | Investigated, nothing built: grain round the escapement measured against stills with edges left out; extra paths where history is short and history clipping each tried and taken out (no better look); found to be the balance's moving shadows and reflections smeared. Findings in `docs/ideas.md` |
| 14b-2 | Still parts keep sharpening: a still pixel's accumulated mean runs up to 1,024 frames once its light can't have changed for 128; window rays tested against each moving part's swept cylinder (`SweptCylinder`), a camera move or material change keeping 32; history means in 32-bit floats; about 0.6 ms a frame full screen |
| 15 | Moving light: Lighting → Moving Light (off by default) turns the studio about the movement's axis once a minute on the wall clock (`MovingLight`), every lighting through one turn (`inStudio`/`fromStudio`, `StudioTurn` for the shadow maps), a change of turn keeping the accumulation at 32 frames; `--light-turn`, `set moving-light`; no measurable GPU cost; `StudioTurnTests`, `LiveRayTracingTests.aTurningLightKeepsTheHistoryShort`, `AppTests.MovingLightTests` |
| 17a | Video export from the command line: `--video` with `--duration`, `--fps`, `--codec h264\|hevc\|prores`, `--speed` (the Time menu's speeds) and `--orbit`, every other `--render` option per frame; each frame a still at its own moment (`Movie`), or window frames through one history; Antikythera's encoder straight from each frame, sRGB-tagged, a file replaced only by a whole one; `VideoCommandTests`, `MovieTests` |
| 17b | File → Export Video… (⌘E): a sheet on the window (`VideoExportSheet`) with length, frame rate, size, speed, turns, quality and format, made into a `Movie` from the window's moment, camera and settings (`VideoExportChoices`), an estimate of time from trial frames at two sizes and of size from measured rates (`ExportEstimate`); progress, Cancel and a Dock progress bar (`VideoExport`, `DockProgress`); the window holds still while it writes; `video`, `video status`, `video cancel` over the control channel; `VideoExportChoicesTests`, `VideoExportTests`, `ControlCommandTests` |
| Bug: GPU hangs | Diagnostics and a safety net, cause not found: each failed command buffer names its passes (`GPUFailure`), a failed still or video frame drawn again up to twice (`GPURetry`), a window's history started afresh after a failed frame (branch `light-2026-12-07`), the control channel's `still` waiting for the window's frames; `scripts/test.sh --validate`, `scripts/soak.sh`, a lock between projects' GPU test runs, uptime and GPU restarts in the conditions line; no failure in about 100,000 stills since the Mac restarted, so most likely the Mac's GPU state, not Lepine (owner, 2026-12-09; [gpu-failures.md](features/gpu-failures.md), "Cause"); `GPUFailureTests`, `GPURetryTests` |

## Batch-end checks

One line per check: when, what it covered, how many points came back and where each went.

- **v1.0 (step 8c, 2026-12-06).** Code-only read of the docs, three agents: general docs 10
  points, movement pages 13, rendering pages 5 plus 2 stale code comments; all fixed in the docs
  or comments, none was a code fault. Fresh-eyes code review: 10 points; 2 acted on
  (`Calibre.init` checks the hairspring's swing; the clock reads `autoupdatingCurrent`, possibly
  no change from `current`, not checked by changing the Mac's zone), 1 to `bugs.md`
  (false surfaces inside ray-traced jewels), 7 to `ideas.md` ("Hardening from the v1.0
  code review"). `state.md` trimmed from 334 to 290 lines: the "Now" section became pointers,
  its green-patches tip moved to `depth-of-field.md`; two untrue rule lines corrected. Metal
  validation (tests, renders, the window): no messages. Assets: nothing under `reference/` or
  from a CAD mesh tracked. A further agent checked the corrections: 4 more fixed (2 state.md
  lines, 2 comments).

- **v1.1 (step 12c, 2026-12-06).** Code-only read of the docs, four agents: general docs 8
  points, app and ray-tracing pages 14, rendering pages 6, movement pages 8 (plus 5 stale code
  comments); all fixed in the docs or comments but 4 that needed no change; `scripts/gpu-tests.txt`
  gained `BadPathTests` and `AccumulationTests`. A further agent checked the corrections: 7 more
  fixed. Fresh-eyes code review: 8 points; 5 fixed with tests where one fits (R2 sample points
  in fixed point, `SampleSequenceTests`; two Fill the GPU faults, two `PathBudgetTests`;
  ray-tracing images kept for two sizes; `FramePart.slabs` read-only), 2 to `bugs.md` (control
  channel after a timeout, a frame failing part-way), 1 to `ideas.md` (a period after a gap).
  `state.md` trimmed from 336 to 303 lines: "Now" rewritten as pointers, "Part 1 is done when"
  moved to this file's Part 1, one untrue decision line corrected, one rule already in
  `CLAUDE.md` removed. Metal validation (250 tests, six renders, the window in every mode): no
  messages. Assets: nothing under `reference/` or from a CAD mesh tracked.

- **Tests still lean (2026-12-11, ahead of v1.2's batch end).** 335 tests, a full run 41 s
  before and 33 s after, the count unchanged. Four Sonnet helpers, one per test group: 17 points.
  Done: each frame slab's outline traced once (`FrameClearanceTests` 6.1 s to 2.8 s, with a skip
  of out-of-reach slabs in `turningPartsClearTheFrame`), one renderer and movement scene for the
  App suites (`SharedMovement`, AppTests 10.0 s to 5.0 s). Tried and dropped, nothing measurable
  saved: the same skip in the pallet fork's test, one outline a part in
  `FlatOutlines.worstOverlap`. Not done: one renderer per Renderer suite (14 files, about 2 s,
  estimated), shared stills in the window ray-tracing tests (about 0.5 s, estimated), shorter
  history baselines (changes the noise), movie codecs written once (would lose the `.mov` check
  for two codecs). No test removed. `RepeatedRenderTests` keeps its 1,000 stills (13.5 s).

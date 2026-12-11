# Build plan

What gets built, in order. Each step ends with something the owner can see or try (or a measured
result), committed. Finished steps are listed in the table below. How each feature works now, how
it was checked and why it is built that way (its "Decisions") is on its page in
`docs/features/`; the detail of a step is in its merge commit (`git log --grep "^Step 7:"`).

**Status:** Part 1 done, tagged `v1.0` (8a skipped). Batch v1.1 done (9 to 12c), tagged `v1.1`;
each version is released on GitHub with a notarized app. Batch v1.2 re-read with the owner
(2026-12-07: step 14a added); steps 13a, 13b-1, 13b-2, 13c, 14a, 14a-2, 14a-3 and 14b-2 done,
14b-1 investigated and parked; next 15 (moving light).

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

# Part 1 — a first working version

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
- Smooth at 120 Hz on the owner's M4 Max (as measured in step 7d-2; step 8a skipped,
  step 8 below).
- Tests pass, docs are current, `main` is tagged `v1.0`.

Measurements come from the GrabCAD models in `reference/` (see `ASSETS.md`); each step that needs
a number measures it there and notes the source in the code.

### 1 — Skeleton

The Swift package with its four modules (`CLAUDE.md`, "Architecture"), a window that opens and
draws a plain background with Metal 4, and `--render <file.png>` that writes one frame to a file
without opening a window. Result: the app opens a window. Tests: one Movement test passes
through `scripts/test.sh`; a Renderer test renders offscreen and checks the image size; running
`--render` writes a PNG.

### 2 — One gear

Procedural wheel geometry: a toothed rim with a real tooth profile, arbor hole, spokes, given a
tooth count and module (tooth size). One wheel drawn shaded and turning. Result: a single
gear spinning. Tests: mesh has no gaps or bad values, tooth count matches, pitch radius matches
module × teeth / 2.

First, the step 1 renderer moves from Metal 4 to the Metal 3 API (owner, 2026-12-04; `state.md`),
retested before any drawing is added. Meshes are laid out so the ray tracer can use them
directly from step 7b.

### 3 — Going train

The going train (barrel, center wheel, third wheel, fourth wheel, escape wheel, and their pinions)
at the positions and sizes measured from the GrabCAD model, each turning at its true speed from
the clock. Plain gray, no plates yet. The train moves as in the real watch: it stands still
between beats and steps forward 6 times a second, the fourth wheel (small seconds) by 1° a
beat, 360 beats a turn (the 6497-2: owner, 2026-12-04, because only its tooth counts are
published). Every angle comes from the escape wheel's position (from the beat count)
times the gear ratio, the direction alternating at each mesh. Result: the whole train turning,
the center wheel once an hour, the fourth wheel once a minute. Tests: ratios give one turn per
hour and per minute (and the hour wheel once in 12 hours at step 4); 360 beats per fourth-wheel
turn; meshing wheels sit at the sum of their pitch radii apart; angles at chosen times.

### 4 — Dial side and hands

Split in two (owner, 2026-12-04): five separate pieces were too many for one session.

#### 4a — Motion works, hands, orbit and zoom

The motion works (cannon pinion, minute wheel, hour wheel: the 12:1 gearing for the hour hand),
measured from the CAD model, and hour, minute and small-seconds hands showing local time, in
Breguet style (owner, 2026-12-04). 12 o'clock points towards the crown (+Y) and the small
seconds sit at 6: the open-face pocket-watch layout (owner, 2026-12-04). Drag to orbit, scroll to
zoom, so the watch can be turned between dial and back; `--render --view dial|back`. Result:
the real time shown by the hands. Tests: hand angles at chosen times including midnight, noon
and a time-zone change; the hour wheel turns once in 12 hours; the motion works mesh without
overlap; the hands sit at different heights.

#### 4b — Dial and reference images

The dial, with numerals, minute track and small-seconds subdial (looks to choose from:
`docs/ideas.md`). Result: the real time on the dial. Tests: reference images of the dial at
10:08:30 (dial side in each style, and the back).

Agreed (owner, 2026-12-04): three styles, ring (open center, the default), full and none,
switched by Movement → Dial and `--dial`; white, Roman numerals, railway track. A see-through dial
waits for transparency in step 7.

### 5 — Escapement and balance

Pallet fork, balance wheel and hairspring. The escape wheel steps forward on each beat, 21,600
beats per hour (6 per second, the 6497-2); the balance swings back and forth and the fork flicks
between its banking pins in step with it. Motion is scripted from the time, not simulated:
- Balance: angle = A · sin(2π · 3 · t), A about 280°; a beat at each pass through center.
- The fork and escape wheel move only while the balance is within ±22° of center (half the 44°
  lift angle in ETA's CT 6497-2); outside it the train is locked. The escape wheel advances half
  a tooth a beat, eased across that window.
- The escape wheel gets its real club teeth (step 3 drew it with ordinary teeth as a stand-in),
  and the train's instant jump at each beat becomes this eased step.
- Hairspring as a spiral that visibly tightens and opens with the balance ("breathes"); built
  as shapes at startup, not each frame (see 5b).

Sources for the model: ETA's technical documents for the 6497-1 and -2 and the research brief in
`reference/research/`. Result: the watch ticking. Tests: beats per second, the escape wheel's
steps keep pace with the train, the fork and escape wheel are never drawn overlapping (checked at
many moments of one beat).

Split in two (owner, 2026-12-04): too much for one session.

#### 5a — Escapement

The timing model (balance angle, the ±22° window, the escape-wheel step, found from the stones' shapes, the fork's angle)
in Movement; the escape wheel's club teeth and the pallet fork with its two stones, measured from
the CAD model. The balance itself is not drawn yet. Result: the fork flicking and the escape
wheel stepping. Tests: as above, without the balance and hairspring.

#### 5b — Balance and hairspring

The balance wheel with its roller and impulse pin, swinging with 5a's timing; the hairspring that
breathes, as about 60 spiral shapes built at startup with the nearest one shown each frame
(meshes are built once: `CLAUDE.md`, "Architecture"; owner, 2026-12-04). Result: the watch
ticking. Tests: the impulse pin sits in the fork's notch during the window.

Agreed (owner, 2026-12-05): a slow-motion choice (the Time menu: real time, 1/10, 1/100), since
the escapement's motion lasts about 8 ms a beat and can't be seen at real speed.

### 6 — Frame

Main plate, barrel bridge, train-wheel bridge, balance cock, pallet bridge, screws, jewels, and the
winding wheels (crown wheel, ratchet wheel) on the barrel bridge. Result: a complete
movement. Tests: every arbor (axle) passes through a jewel or bearing in each plate or bridge it
crosses; nothing overlaps (checked by bounding volumes); the movement measures ETA's published
Ø 36.60 mm and 4.50 mm high, with 17 jewels. ETA's parts list and assembly order are the
checklist of parts.

Split in two (owner, 2026-12-05): too much for one session. Outlines are drawn from a few
measured dimensions (lines and arcs), not traced from the CAD meshes. ETA's size is checked
within a stated tolerance, since the CAD model differs a little (Ø 37.2 mm plate, about 4.2 mm
high without the dial).

#### 6a — Plates and bridges

Main plate (with its sinks for the barrel, wheels and motion works), barrel bridge, train-wheel
bridge, pallet bridge and balance cock, with holes where the arbors pass. Movement → Frame and
`--frame on|off` show or hide them, since the bridges cover most of the train from the back.
Result: a complete-looking movement. Tests: every arbor passes through a hole in each plate or
bridge it crosses; frame parts keep clear of moving parts; overall size against ETA's.

#### 6b — Jewels and screws

The 14 jewels the movement adds to the impulse pin and the two pallet stones (two each for the
center, third, fourth, escape and pallet arbors; a hole jewel and a cap jewel at each end of the
balance staff, in Incabloc-style shock settings), and the frame's screws (ETA's parts list:
3 barrel-bridge, 2 train-bridge, 1 balance-cock, 2 pallet-bridge), in the bridges' screw sinks.
All shown and hidden with Movement → Frame. Tests: 17 jewels, one on each pivot it carries; nothing
that moves reaches into them.

#### 6b-2 — CI on GitHub (owner, 2026-12-05; before 6c)

Done, then turned off (owner, 2026-12-05): GitHub's Macs are slow, virtual and have no real GPU,
so CI ran only part of the tests and made steps wait. `ci.yml` is deleted; see
[testing.md](testing.md#no-ci).

GitHub builds Lepine and runs its checks on every push to `main` and every pull request, so "the tests pass" has a
witness besides the session. Add `.github/workflows/ci.yml` (the template's has the shape) on
GitHub's `xcode-27` runner (macOS 27 with Xcode 27, Apple silicon). It runs `scripts/check-docs.py`,
the build, and every test that doesn't need the GPU: GitHub's Macs are virtual, without a real
GPU, so tests that render (at least `ReferenceImageTests`; the step lists the rest) are left out
of the CI run by a written list, and still run on the Mac in every session. Then delete the "No CI
yet" note from `CLAUDE.md`.

The owner sees: a green check or red cross beside each commit and pull request on GitHub. Tested
by a passing run, and by a test broken on purpose on a throwaway branch, which must turn it red.

#### 6c — Winding works and regulator

The crown wheel, ratchet wheel, click and click spring on the barrel bridge, with their screws
(ratchet, crown-wheel, click), standing still (they turn only while winding, which isn't
modeled); and the hairspring's stud and regulator pins on the balance cock, with the plates that
carry them (the spring's outer end ends in the air until then). Tests: the crown and ratchet
wheels' teeth interlock; the regulator pins clear the hairspring.

Split from 6b (owner, 2026-12-05): too many parts for one session.

#### 6d — Calibre refactor (no visible change)

Lepine will show several movements in one app, picked from a menu, instead of one app per
movement (owner, 2026-12-05; changes the fixed architecture, owner approved). Before this step
the movement was the ETA 6497 by construction: Movement was written as enum namespaces with
static members (`GoingTrain`, `Escapement`, `Balance`, `Frame`, `MotionWorks`, …), `Arbor` was a
fixed list of the 6497's arbors, and the App called `Watch.parts` / `Watch.pose(at:)` directly.
The core logic was already generic (ratio propagation, mesh phasing, escapement solving from stone shapes), and
Geometry and Renderer didn't know which movement they draw.

- A calibre abstraction in Movement: whatever the App and tests actually need (parts, meshings,
  axes, pose at a time, frame parts, dial, beat rate, escapement parameters). The current code
  becomes the ETA 6497 calibre with the least churn: existing files and numbers stay where they
  are; nothing is re-derived or re-measured.
- Each calibre defines its own arbors.
- Part placement as a tree of frames (each part placed relative to a parent frame) instead of a
  flat "arbor axis + angle". The 6497 doesn't need it, but a tourbillon (cage carrying the
  escapement) and later multi-axis tourbillons will. Build only the tree, not any tourbillon.
- Done when: every existing test passes unchanged and the reference images at 10:08:30 are
  identical. Any visible difference is a bug in the refactor, not something to re-approve.
- No step 7 work: materials and ray-tracing structures come later and build on this.

#### 6e — moved to the ideas (owner, 2026-12-05)

The ETA 6498 and a Movement menu were planned here; they are now in `docs/ideas.md`. No second
movement is built until the 6497 and the app's features are complete (owner, 2026-12-05).

### 7 — Materials and lighting

The quality bar is a macro product photo, so this is four sub-steps. Ray
tracing needs an M3 or later, which the project requires (`state.md`). 7a never depends on ray
tracing, so there is always a good-looking version to fall back to. Tests for each: reference
images at fixed times and angles.

#### 7a — Materials and studio lighting

Physically based materials (shading that follows real light physics; Filament's documentation is
the reference): gilt brass, polished and brushed steel, ruby, enamel dial. Lit by a studio
environment image (HDRI, from Poly Haven, CC0), with reflections that blur on rougher surfaces.
Result: metal that looks like metal, without ray tracing.

#### 7b — Ray-traced reflections, shadows and ambient occlusion

Hardware ray tracing for reflections between parts (gears in the polished plate, screws in
neighboring bridges), soft shadows and the darkening in gaps between parts, cleaned up with the
MetalFX denoiser. Result: the parts sit in and reflect each other. Split in two (owner,
2026-12-05), because a clean real-time image needs the denoiser and its inputs on top of the ray
tracing itself:

- **7b-1 — Ray tracing in still images.** Reflections between parts and shadows of the studio's
  light, in `--render`, many samples a pixel averaged so the image is clean without a denoiser;
  `--ray-tracing on|off` keeps the 7a look reachable. The window keeps the 7a look.
- **7b-2 — Ray tracing in the window.** The same at one sample a pixel, at full resolution
  (owner, 2026-12-05: measure first, then decide), with motion vectors; View menu switches for
  ray tracing and the denoiser; the frame rate checked. MetalFX's denoiser measured 13 to 25 ms a
  frame and softened the picture, so temporal accumulation became the default and MetalFX a menu
  choice (owner, 2026-12-05).

#### 7b-3 — A good-looking picture without ray tracing

Ray tracing in the window keeps the GPU busy enough to run the fans (owner, 2026-12-05), so the
non-ray-traced picture should look as good as it can: screen-space ambient occlusion (darkening
from the depth image in gaps, under wheels and at tooth roots, applied to the studio light and to
metal's reflections). First, `--render` prints the GPU time of the non-ray-traced picture too, so
both can be compared; the cost of each is reported. Ray tracing stays the window's default until
the owner has seen the result and the numbers (owner, 2026-12-05). The still-parts sharpening and
per-effect switches are parked in `docs/ideas.md`.

#### 7c — Finishes and rubies

The finishes of a real movement, in three sub-steps (owner, 2026-12-05), because each is its own
rendering technique with its own tests and reference images:

- **7c-1 — Machined finishes** (done): Côtes de Genève, perlage and circular graining as grooves
  that stretch reflections; Movement → Finishes switches each ([Finishes](features/finishes.md)).
- **7c-2 — Blued steel** (done): screws, hands and hairspring under a thin oxide film whose
  color shifts with the viewing angle; all deep blue, the hands included (owner, 2026-12-06)
  ([Blued steel](features/blued-steel.md)).
- **7c-3 — Ruby refraction** (done): ray-traced jewels are clear ruby, bent, absorbed and
  reflected inside, with a red fluorescent glow; the color matched to Panerai jewels (owner,
  2026-12-06) ([Ruby jewels](features/ruby.md)).

#### 7d — Clean edges, depth of field, frame rate

Antialiasing for thin teeth and hairspring coils, an optional macro-lens depth of field, and a
check that 120 Hz holds on the owner's M4 Max with everything on. Result: the finished look.
Split in two (owner, 2026-12-06), each its own technique with its own tests and reference images:

- **7d-1 — Clean edges** (done, [Antialiasing](features/antialiasing.md)): temporal antialiasing in the window (a sub-pixel camera jitter each
  frame, resolved against last frame's picture through the motion vectors, in every lighting but
  MetalFX, which smooths edges itself, and Denoiser → None, kept raw); stills supersampled (each batch of samples drawn at its own
  point in the pixel); geometric specular antialiasing against sparkle on curved polished parts;
  Image → Antialiasing and `--antialiasing` to compare.
- **7d-2 — Depth of field, then the 120 Hz check** (done, [Depth of field](features/depth-of-field.md)):
  a macro lens's blur, Image → Depth of Field and `--depth-of-field`; at full screen everything
  fits 120 Hz but f/4 (accepted, owner 2026-12-06).

### 8 — Polish and v1.0

Split in three (2026-12-06):

- **8a — Smoothness** (skipped, owner 2026-12-06): each frame posed at the moment it reaches the
  screen, and a one-minute frame-time check. Parked in `docs/ideas.md`; "Smooth at 120 Hz" in
  Part 1's done-list (above) stands as measured in step 7d-2 by View → Show Statistics, with no
  frame-time test.
- **8b — About and v1.0 dressing:** an About panel with credits, version 1.0 and an icon for
  `Lepine.app`, README screenshots; full-screen mode checked.
- **8c — v1.0:** batch-end checks (`docs/howto.md`), reference images re-approved by the owner,
  tag `v1.0`.

Better shadows without ray tracing (owner asked 2026-12-05/06; built in step 13b-1,
[cast-shadows.md](features/cast-shadows.md)) wait for Part 2: a feature with options to weigh, not polish (Claude's
recommendation, left to Claude by the owner, 2026-12-06).

# Part 2 — improving a working version

How it works (keep this; adjust with the owner):
- **Batches:** work in themed batches of 3–5 steps, chosen with the owner from `docs/ideas.md`
  and written here before they're built. Finish a batch, the owner uses the result for a while,
  then re-read the next batch's outline with them and adjust it. Step numbers carry on from
  Part 1.
- **Kinds of session:** feature steps, bugs and a cleanup every few steps run through
  `/next-step` ("Kind of session"); tweaks and small bugs run through `/light-step`.
- **Versions:** tag `main` at the end of each batch (`v1.1`, `v1.2`, …).
- **End of a batch:** before tagging, the batch-end checks in `docs/howto.md`. What each found is
  noted under "Batch-end checks" above.
- Start a step's session with `/next-step`.

Batches are chosen from the owner's wishes and `docs/ideas.md` (marked "Planned: step N" there;
the details stay in that file). The batches after the current one are outlines: before starting
each, re-read it with the owner after they've used the result, and adjust.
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

## Part 2 order (owner, 2026-12-06)

Camera and performance first, because measuring makes every later rendering step checkable;
then light and shadow, the owner's open wish; then features that explain the movement, the watch
around it, choices of look, and only then a second movement (`CLAUDE.md`). Batches after v1.2 are
outlines: re-read with the owner before each.

### Batch v1.1 — Camera and performance

- **9 — Panning (done):** shift-drag and right-drag move the camera sideways (plain drag still orbits);
  View → Reset View brings it back. Panning moves the orbit target, so depth of field's focus
  moves with it. Small; `OrbitCamera` and the window's mouse handling.
- **10 — Control channel (done):** with `--control`, the running app listens on a Unix socket (a local
  file only the owner's account can open, not the network) for plain-text lines: set any View-menu
  option, read the statistics (fps, GPU time), read or set the camera, save a screenshot to a given path. Off by default. For checking the real window and for step 11's measurements without
  clicking menus. App module, plus copying a presented frame in Renderer; Apple frameworks only; tests send commands and read replies.
  Foldscape parked the same idea; Lepine's could be reused there later.
Goals for frame rate and quality (owner, 2026-12-06): image quality first; by default the
window uses all the GPU it has, so it looks better on faster GPUs years from now without a code
change (as glclock did); every effect stays a menu switch, to turn on and off for fun. How
fast the grain settles after a camera move depends on frames, not paths a pixel: about 45 frames
whatever each traces, so 0.4 s at 120 fps and 1.4 s at 30; more paths a frame lower the grain
left (measured in step 11b-2: [performance.md](features/performance.md)).

- **11a — Frame rate and frame timing (done):** Performance → Frame Rate: 120 / 60 / 30 (30 for fun and low
  power: it doesn't improve the picture), also `set frame-rate` over the control channel. Old
  step 8a: frames driven by a display link and each posed at the moment it reaches the screen,
  so the balance doesn't judder. A frame check over the control channel, `frames <seconds>`
  (not a separate `--measure-frames` launch, so 11b can measure mode after mode without
  relaunching): frames drawn, refreshes missed, GPU time, slowest frame preparation, how far
  posing missed the screen time. Each GPU pass named, for 11b's trace.
- **11b — Measure (done):** watts as well as milliseconds, and what macOS can say about why
  (owner agreed, 2026-12-06). Split (owner, 2026-12-06): 11b-1, the tools (per-pass GPU times,
  thermal state, `record`, `still`, `samples`, a stopped watch, `scripts/settling-time.swift`;
  [control-channel.md](features/control-channel.md), "Measuring"); 11b-2, the measurements, with
  `powermetrics`, `xctrace` and `metalperftrace`, repeatable with `scripts/measure-performance.py`.
  Results, and why a smaller image enlarged by MetalFX isn't worth building:
  [performance.md](features/performance.md).
- **12 — Cleanup:** before v1.2 rewrites shaders. Split (owner, 2026-12-06) so the no-change
  check of the first isn't muddied by the mesh change of the second:
  - **12-1 — Hardening (done):** renderer items from the v1.0 code review: Swift and Metal
    struct layouts and the constants the shaders copy from Swift checked by one GPU test suite (rather than passing the constants in: the shaders stay as
    they are), `MovementScene` placement checked against `Calibre.transform`, one rule for
    "clear", `FrameHistory` matching a part's identity. No visible change.
  - **12-2 — Jewel surfaces (done):** ray-traced jewels had faces inside them where their stacked
    slabs met; jewels are now turned (a stepped cross-section spun round the arbor), one closed
    surface, and plates and bridges keep their slabs (owner, 2026-12-06):
    [ruby.md](features/ruby.md).
  - **12-3 — Not-a-number samples (done):** the green patches came from GGX sampling taking the
    root of a negative number about once in 370,000 paths; fixed, and the accumulation, the
    tracer and the control channel now drop and count bad values and failed frames:
    [ray-tracing.md](features/ray-tracing.md), "Bad paths". The GPU hangs remain, with another
    cause (`docs/bugs.md`).
- **12b — The best the GPU can do (done):** Performance → Ray Tracing Paths, Fill the GPU at every
  frame rate (owner, 2026-12-06), One a Frame for less power. Results:
  [performance.md](features/performance.md), "Filling the GPU". As planned: the window measures each frame's GPU busy time (11b's
  per-pass counters) and raises the
  samples a pixel a frame until the frame's time at the chosen rate is nearly full, backing off
  before it overruns. The default; a View-menu choice keeps one sample a frame (lighter). Every
  existing switch stays. Replaces step 16's fixed presets (owner, 2026-12-06). Sizes its steps
  from 11b's numbers.
  Measured in 11b-2 on the M4 Max, full screen: at 120 fps one path a pixel already fills the GPU
  (idle 0.1%, 42 W), so there is room for more paths only at 60 fps (2 paths, 17 W) or 30 (4
  paths, 23 W); each path costs about 3.2 ms; filling the GPU draws 52–59 W.
- **12c — Batch-end checks and v1.1 (done):** the checks in `docs/howto.md` (below, "Batch-end
  checks"), the fresh-eyes review's small fixes, version 1.1, the tag and a notarized release.

Not built (owner, 2026-12-06): switching to a lighter mode on battery. The app isn't used on
battery; Performance → Frame Rate (11a) covers it by hand.

### Batch v1.2 — Light and shadow

- **13 — Shadows** (split, owner, 2026-12-07): ray-traced shadows on metal came from how much
  of a surface's reflection was covered, not from where the studio's lamps are, so they were
  soft and pointed nowhere; and a shadows-only mode turns every polished part's reflections
  black, so it is a look choice, not a power one.
  - **13a — The lamps cast shadows (done):** the studio's two bright lamps split off and shadow
    rays aimed at them (lamp sampling, owner's choice 2026-12-07, after filtered importance
    sampling speckled); Lighting → Ray Tracing: Off / Shadows / Shadows and Reflections, Lighting →
    Lamp Shadows on by default (owner, 2026-12-07). How and why: [ray-tracing.md](features/ray-tracing.md).
  - **13b — The picture without ray tracing** (split, owner, 2026-12-07): ray tracing's Shadows
    mode is the full tracer without reflections, so it saves no power; the picture with ray
    tracing off stays the cheap, grain-free one, checked against the ray-traced picture of the
    same scenes.
    - **13b-1 — Cast shadows (done):** soft shadow maps (PCSS, sized from each light's real width) from
      the studio's two bright lamps and its large softbox, so ray tracing off gets their shadows;
      Lighting → Lamp Shadows works in both modes. Tests require the shadows to fall where the
      ray-traced ones do, and the light where nothing is in the way to stay as it was. Options
      and reasons: [cast-shadows.md](features/cast-shadows.md), "Decisions".
    - **13b-2 — GTAO (done):** Activision's ground-truth ambient occlusion (2016) in place of
      SAO, set and checked against ray-traced stills and tests; the dark grey halos SAO drew on
      the back are gone (owner agreed, 2026-12-07). How and why:
      [ambient-occlusion.md](features/ambient-occlusion.md).
  - **13c — Speed choices (done):** not light and shadow, but asked for by the owner
    (2026-12-07) and small: the Time menu from 1/1000 to ×3600 and Paused, Faster and Slower:
    [speed.md](features/speed.md). Beat stepping stays in "Seeing how it works".
- **14a — Resolution scaling (done):** Performance → Resolution Scaling: Off, Dynamic (default), 50%,
  33% (owner, 2026-12-07). A ray-traced frame traced smaller and enlarged by MetalFX's temporal
  scaler in place of the temporal antialiasing; Dynamic only when frames fall under 75% of the
  chosen rate, never below half, paths first (owner, 2026-12-07: image quality over a sustained
  120 fps). Built for the M4 Pro with a 5K display; on the M4 Max it doesn't step in. How and why:
  [resolution-scaling.md](features/resolution-scaling.md).
- **14a-2 — Menus split (done):** View, Movement, Lighting, Image, Time and Performance in place
  of one View menu (owner agreed, 2026-12-07); saved settings and control-channel names
  unchanged. The table: [app-and-render.md](features/app-and-render.md), "How to use it".
- **14a-3 — More statistics (done):** View → Show Statistics and the control channel's `stats`
  add the GPU's busy share, clock and watts, the GPU memory Lepine holds and its CPU share, none
  needing `sudo`, "–" where macOS gives none; no new menu setting. No CPU watts (owner,
  2026-12-07: they read 0 on macOS 27 without an Apple entitlement) and no temperatures (owner,
  2026-12-07). How and why: [app-and-render.md](features/app-and-render.md), "Statistics overlay".
- **14b — Accumulation tuning** (split, owner, 2026-12-07; after 14a, so the final pipeline is
  tuned once):
  - **14b-1 — Less grain round the escapement (investigated, parked):** extra paths where the
    history is short, then history clipping, each measured and taken out: neither looked better.
    The blotches under the balance are mostly its moving shadows and reflections smeared, not
    grain. What was measured and what is left (A-SVGF): `docs/ideas.md`.
  - **14b-2 — Still parts keep sharpening (done):** past the 32-frame cap, up to 1,024 frames,
    where no path crosses the space a moving part turns through and the camera and materials
    haven't changed (owner agreed, 2026-12-07; the exact per-ray test kept at about 0.35 ms, owner
    2026-12-07). Weighting frames by their paths was dropped (owner agreed, 2026-12-07: no change
    with a steady path count). How and why: [ray-tracing.md](features/ray-tracing.md).
- **15 — Moving light (done):** Lighting → Moving Light turns the whole studio about the
  movement's axis once a minute, like a turntable, off by default (owner, 2026-12-07); the long
  averaging stands down while it turns. A sunbeam with a hard shadow stays in `docs/ideas.md`.
  How and why: [moving-light.md](features/moving-light.md).
- **16 — dropped (owner, 2026-12-06):** fixed quality presets. Step 12b fills the GPU on its
  own, and the frame rate and the switches stay in the menus.
- **17 — Video export** (split, owner, 2026-12-08: the owner asked for a menu item as well as
  the command line, as Foldscape has):
  - **17a — The command line (done):** `Lepine --video out.mp4` with `--duration`, `--fps`,
    `--codec h264|hevc|prores`, `--orbit <turns>` and `--speed` (the Time menu's speeds), sharing
    `--render`'s other options; frame n posed at the start time plus n ÷ frame rate seconds times
    the speed; ray-traced stills by default. The encoder is Antikythera's `MovieWriter` (MIT, same
    owner; itself adapted from Foldscape's): AVFoundation's hardware encoders, each frame straight
    to the encoder, tagged so QuickTime shows the frames' colors, a file replaced only once the
    new one reads back whole; 8-bit HEVC, since the frames are 8-bit (owner agreed, 2026-12-08);
    no ffmpeg.
  - **17b — File → Export Video… (done):** a sheet starting from the window's view, time and
    settings: length, frame rate, size, speed, orbit, quality (ray-traced or the window's look) and
    format, with an estimate of frames, time (trial frames on this Mac) and file size; a save
    panel; progress and Cancel, and progress on the Dock icon. The window holds still while a movie
    is written, its menus still answering (owner, 2026-12-08). Built on 17a's `Movie.write`; the
    control channel's `video`. No resume: frames take under a second, so a stopped export is
    started again.
  - **17c — Batch-end checks** (`docs/howto.md`), then tag and release `v1.2`.

### Later batches (outlines)

- **Seeing how it works:** stepping a beat at a time while paused (speeds and pause: step 13c); an escapement
  close-up with each phase named (needs the stepping), with click to focus; part labels on
  hover; exploded view; cutaway. The tick sound is small enough for a `/light-step`.
  - Exploded view (owner, 2026-12-09): model it on antikythera's step 19a
    (`dk-notice/antikythera`, `docs/features/exploded-view.md`, `ExplodedView.swift`): its
    controls (menu item easing apart over a second, slider, control-channel `explode`,
    `--explode 1` for stills and `0:1` for movies) and its tests, above all "no part passes
    another" (its open bug: the case stays while the Main Plate moves through it). Differently
    from it: the six named groups in `docs/ideas.md`, not layers found from depth (that gives
    every wheel its own layer), and no stretched parts (a watch's arbors are part of their
    wheels; jewels and screws go with their plate or bridge). Check the lighting first on a
    taller scene: shadow-map sharpness and smearing while parts move (guesses, not measured).
- **The watch itself:** case, crystal and crown with an opening case back (first: winding needs a
  crown); the mainspring running down; winding and hand-setting by the crown with the mechanism
  moving.
- **Make it yours:** more dial looks and the see-through dial; a settings window, last, gathering
  every option that exists by then; a screen saver.
- **More movements:** a cleanup first (tests off the 6497-only names, explicit roles for frame
  parts, the 6497 numbers out of `OrbitCamera`), then the ETA 6498 and the Movement menu. The
  2824-2 waits for the answers listed in `docs/ideas.md`.

Left parked: motion blur (it fights the antialiasing and accumulation, and slow motion makes it
moot).

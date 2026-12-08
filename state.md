# State

Updated: 2026-12-08 (step 17b done; GPU hang bug plan agreed, not started)
Last workflow retro: 2026-12-06

<!-- template:start state-rules -->
A current snapshot, rewritten at the end of every step, never appended to. How a feature behaves
belongs on its page in `docs/features/`; working rules are in `CLAUDE.md` and `docs/plan.md`.
Don't repeat those here: point to them.

Keeping it short without losing anything:
- **"Now" covers the current batch only.** Finished batches are in `docs/plan.md`'s table; a
  finished step's detail is on its feature page and in its merge commit.
- **Nothing here repeats another doc.** A line that would is a pointer instead.
- **Rules are never cut to save space.** A rule leaves this file only to a place every session
  reads, or when a test enforces it (then name the test).
- **Before deleting a line, give it a home** if it holds anything not written elsewhere (a feature
  page, `docs/plan.md`, `docs/ideas.md`, `docs/tweaks.md`).
- At each batch end, a fresh agent lists stale or repeated lines (`docs/howto.md`, "Batch-end
  checks").
<!-- template:end state-rules -->

## Now

- Batch v1.1 "Camera and performance" (steps 9–12b) is done: batch-end checks in step 12c, `main`
  tagged `v1.1` and released on GitHub with a notarized app (`docs/howto.md`, "Releasing a
  version"). Batch v1.2 "Light and shadow" (re-read with the owner 2026-12-07, step 14a added):
  step 13a done (the studio's two bright lamps cast aimed shadows; [ray-tracing.md](docs/features/ray-tracing.md)).
  Step 13c (speed choices, 1/1000 to ×3600 and Paused) moved forward and done at the owner's
  request ([speed.md](docs/features/speed.md)). Step 13b split (owner, 2026-12-07): 13b-1 done
  (without ray tracing the softbox and two lamps cast soft shadows by shadow maps;
  [cast-shadows.md](docs/features/cast-shadows.md)); 13b-2 done (GTAO in place of SAO, set against ray
  tracing, the back's dark halos gone; [ambient-occlusion.md](docs/features/ambient-occlusion.md)).
  Step 14a done (Performance → Resolution Scaling; [resolution-scaling.md](docs/features/resolution-scaling.md));
  the owner tried it and found it good (2026-12-07), not yet on the M4 Pro with the 5K display
  it was built for. Step 14a-2 done: the View menu split into View, Movement, Lighting, Image,
  Time and Performance ([app-and-render.md](docs/features/app-and-render.md), "How to use it");
  the owner tried it and found it good (2026-12-07). Step 14a-3 done: Show Statistics and `stats`
  add GPU busy, clock, watts, GPU memory and app CPU without `sudo`
  ([app-and-render.md](docs/features/app-and-render.md), "Statistics overlay"); not yet tried
  by the owner. Step 14b split (owner, 2026-12-07): 14b-1 (grain round the escapement)
  investigated and parked, nothing built: the blotches under the balance are its moving shadows
  and reflections smeared, and neither extra paths nor history clipping looked better (findings
  and what's left to try: `docs/ideas.md`). Step 14b-2 done: still pixels average up to 1,024
  frames once their light can't have changed for 128 frames, about 0.6 ms a frame full screen
  ([ray-tracing.md](docs/features/ray-tracing.md), "Long averaging"); the owner tried it and
  found it good (2026-12-07). Step 15 done: Lighting → Moving Light turns the studio about the
  movement's axis once a minute, off by default ([moving-light.md](docs/features/moving-light.md));
  the owner tried it and found it good (2026-12-07).
  Step 17 split (owner, 2026-12-08: a menu item as well as the command line, as Foldscape
  has): 17a done, `--video` writes a movie, each frame a `--render` still at its own moment, with
  `--speed` and `--orbit`; 17b done, File → Export Video… (⌘E), a sheet with an estimate,
  progress, Cancel and a Dock progress bar, and the control channel's `video`
  ([video-export.md](docs/features/video-export.md)); neither yet tried by the owner. Next: 17c,
  the batch-end checks and `v1.2` (`docs/plan.md`). Finished steps: `docs/plan.md`'s table; what Fill the GPU settled on:
  [performance.md](docs/features/performance.md).
- Open faults: a ray-traced still came out 1.8% too light in its shadows about 1 time in 60,
  and hung the GPU about 1 in 150, when a surface pass overlapped the last batch's tracing:
  fixed (the CPU waits), guarded by `RepeatedRenderTests`. GPU hangs remain: one in about
  6,600 stills, but on 2026-12-07 a full test run hung in some GPU test about half the time,
  with or without step 13a, and during step 14a `RepeatedRenderTests` alone failed 4 of 4 runs
  on `main` too; a failed run is run again. **Next session (owner, 2026-12-08): the GPU hang bug,
  before step 17c**, by the plan in `docs/bugs.md` ("GPU hangs while drawing ray-traced frames",
  "Plan"): sub-step A (diagnostics) first, then stop for the owner. New lead: another Metal
  project's tests and app ran on this Mac during many failing runs. Close
  Lepine before measuring: it fills the GPU by default. Tests run one at a time
  ([testing.md](docs/testing.md#running-them)). A measurement that sees a failed frame or a bad
  path is taken again ([performance.md](docs/features/performance.md)).
- The MetalFX crash after a failed GPU frame (`docs/bugs.md`): a guard (a new scaler after a
  failed frame) waits on branch `light-2026-12-07`, reviewed, not merged: every full test run on
  2026-12-07 failed on GPU hangs, `main` too. The owner chose to wait (2026-12-07); merge it after
  a passing full run if the crash comes back, or in any later session.
- No CI (owner, 2026-12-05): `scripts/test.sh` on the Mac before each merge is the check
  ([testing.md](docs/testing.md#no-ci)).
- What the app shows: [docs/features/README.md](docs/features/README.md) and the README; how to
  build, run, check and measure it (desktop control, `--control`): `docs/howto.md`. The older
  6497 names (`Watch`, `GoingTrain.angle`, …) and what a second calibre needs:
  [calibres.md](docs/features/calibres.md).

## Decisions that steer future work

Only what a step in any area must respect, one line each, with who decided and when.

### Project

- Architecture, platform and dependency rules: `CLAUDE.md`, "Architecture (fixed)" (Claude
  proposed, owner approved, 2026-12-04).
- Several movements in one app, picked from a Movement menu, not one app per movement; each is a
  calibre in Movement sharing one engine. This changed the fixed architecture (owner approved,
  2026-12-05). Part placement becomes a tree of frames so a tourbillon can come later (step 6d).
- No second movement until the 6497 and the app's features are complete: step 6e (ETA 6498 and
  the Movement menu) moved to `docs/ideas.md` (owner, 2026-12-05).
- Every part is generated by code; GrabCAD models are for measuring only and never committed
  (`ASSETS.md`) (owner, 2026-12-04).
- Motion is driven from the clock through the gear ratios, and the escapement is scripted, not
  physically simulated, so the time shown can't drift (owner, 2026-12-04).
- Renderer: Metal, not RealityKit, for the quality ceiling (owner, 2026-12-04); the Metal 3 API,
  not Metal 4, because it is better documented and Metal 4 adds nothing visible here (owner,
  2026-12-04).
- M3 or later required; hardware ray tracing and MetalFX may be used freely (owner, 2026-12-04).
- Lighting is image-based from Poly Haven's "Studio Small 09" (2k, CC0, committed), not lights
  placed in code; plates and bridges rhodium-plated (silver) with gilt wheels (owner,
  2026-12-05). Details and reasons: [materials-and-lighting.md](docs/features/materials-and-lighting.md).
- Antialiasing: temporal in the window (not after MetalFX or Denoiser → None), supersampled at
  16 points a pixel in stills, plus geometric specular antialiasing; on by default, Image →
  Antialiasing to compare (owner approved the plan, 2026-12-06). Details:
  [antialiasing.md](docs/features/antialiasing.md).
- Ray-traced rubies are clear, with an estimated red fluorescence, colored to match Panerai
  jewels; the studio-lit picture keeps them opaque (owner, 2026-12-06). Details:
  [ruby.md](docs/features/ruby.md).
- Machined finishes as a decorated 6497 (Côtes de Genève on bridges, perlage on the plate,
  circular graining on the wheels), each switched in Movement → Finishes, all on by default (owner,
  2026-12-05); drawn as grooves worked out per pixel, not textures. Details:
  [finishes.md](docs/features/finishes.md).
- Ray tracing: stills average 256 samples a pixel (7b-1); the window traces every pixel at full
  resolution (paths a pixel: Performance → Ray Tracing Paths, below) and cleans up the grain by temporal accumulation by default, MetalFX's denoiser or
  none being Lighting → Denoiser choices (MetalFX took 13 to 25 ms a frame and softened the picture);
  `--ray-tracing off` and Lighting → Ray Tracing keep a non-ray-traced fallback (owner,
  2026-12-05). How it works: [ray-tracing.md](docs/features/ray-tracing.md).
- Quality goals (owner, 2026-12-06): image quality first; by default the window uses all the
  GPU it has, so it improves on faster GPUs without a code change; every effect stays a
  menu switch; Performance → Frame Rate 120 / 60 / 30. Reasons: `docs/plan.md`, batch v1.1.
- Performance → Resolution Scaling: Off, Dynamic (default), 50%, 33%; Dynamic scales only when frames
  fall under 75% of the chosen rate, never below half, paths first (owner, 2026-12-07: image
  quality over a sustained 120 fps; [resolution-scaling.md](docs/features/resolution-scaling.md)).
- Statistics read the Mac without `sudo`: IOReport (private, opened at run time, "–" if it
  can't be read) for GPU watts and clock; no CPU watts (they read 0 on macOS 27 without an
  Apple entitlement) and no temperatures (SMC keys differ by chip) (owner, 2026-12-07; step
  14a-3). `powermetrics` stays the measuring reference.
- Video export: Antikythera's encoder, each frame straight to it, 8-bit (HEVC too, since the
  frames are 8-bit), tagged with the sRGB curve so players match the stills; ray-traced stills by
  default; `--video` its own option sharing `--render`'s; `--speed` only the Time menu's speeds
  (owner, 2026-12-08; step 17a, [video-export.md](docs/features/video-export.md)). In the app the
  window holds still while a movie is written, rather than drawing a few frames a second (owner,
  2026-12-08; step 17b).
- Moving light: the whole studio turns about the movement's axis (turntable), not a new lamp;
  off by default; once a minute on the wall clock (owner, 2026-12-07; step 15,
  [moving-light.md](docs/features/moving-light.md)).
- Window accumulation: still pixels average up to 1,024 frames; a moving part's whole turning
  cylinder (not just what rays met), a camera move or a material change keeps a pixel at 32;
  every traced ray tested exactly, about 0.35 ms full screen, over a cheaper approximate test
  (owner, 2026-12-07; step 14b-2, [ray-tracing.md](docs/features/ray-tracing.md), "Decisions").
- Performance → Ray Tracing Paths fills the GPU at every frame rate by default; One a Frame is the
  way to save power (owner, 2026-12-06, step 12b). How it decides:
  [performance.md](docs/features/performance.md), "How Fill the GPU decides".
- Without ray tracing the picture should look as good as possible, because ray tracing ran the
  fans: screen-space ambient occlusion (GTAO since step 13b-2, its reach set against ray-traced
  tests), on by default with ray tracing off; ray tracing stays the
  window's default (owner, 2026-12-06, after seeing the timings)
  (step 7b-3; [ambient-occlusion.md](docs/features/ambient-occlusion.md)).
- Without ray tracing, shadow maps (not hardware shadow rays: the low-power picture) of the
  softbox and the two lamps, under the same Lighting → Lamp Shadows switch; checked against the
  ray-traced picture only where it is exact (lamp shadows' place, polished reflections), since
  its matte softbox shadows are too faint (owner, 2026-12-07; step 13b-1,
  [cast-shadows.md](docs/features/cast-shadows.md), "Decisions"). They take away 40% of the
  blocked light, not all, because full depth looked too dark (owner, 2026-12-07).
- Ray-traced shadows of the studio's two bright lamps by lamp sampling (owner's choice,
  2026-12-07), Lighting → Lamp Shadows on by default though 120 fps full screen doesn't hold on an
  M4 Max, where Dynamic resolution scaling doesn't step in (owner, 2026-12-07); Lighting → Ray Tracing: Off, Shadows, Shadows and
  Reflections (step 13a; [ray-tracing.md](docs/features/ray-tracing.md), "Decisions").
- The movement modeled is the ETA 6497-2 (21,600 beats an hour), not the -1, because only the
  -2's tooth counts are published; layout still from the -1 CAD model (owner, 2026-12-04).
- Motion follows the real watch: the train and small-seconds hand step 6 times a second rather
  than sweep; the balance swings as a sine of about 280°; the escapement acts only within ±22° of
  the balance's center (half the 44° lift angle, the same for the -1 and the -2 per ETA) (from the
  owner's research brief, written into the plan 2026-12-04). Details: `docs/plan.md`, step 5.

- The escape wheel stands as far on as the pallet stones allow, found from their shapes for the
  moment's fork angle (still a function of the time alone). The stones are set differently from
  the CAD model so each beat is exactly half a tooth (step 5a; reasons in
  [escapement.md](docs/features/escapement.md)).
- Each beat's motion takes the 8.3 ms before the beat and ends on it, so whole seconds stay exact
  (step 5a).
- During the lift the fork points at the impulse pin, set at 1.262 mm (not the model's 1.04) so
  it carries the fork exactly between the bankings; the horns are shaped to the pin's path
  (step 5b; [balance.md](docs/features/balance.md)).
- The Time menu (slow motion agreed 2026-12-05, 1/1000 to ×3600 and Paused 2026-12-07) is the
  App's clock running at another speed from the moment chosen; Movement still only takes a time,
  and real time is shown again on return ([speed.md](docs/features/speed.md)).
- Measured numbers come from `scripts/measure-cad.py` (the GrabCAD model's VRML export), and
  only numbers are copied into the code (step 3; motion works added in step 4a).
- Dial layout: 12 o'clock towards the crown (+Y), small seconds at 6: the open-face pocket-watch
  layout (owner, 2026-12-04). Breguet hour and minute hands (owner, 2026-12-04). The hands are
  deep blued steel like the screws and hairspring (owner, 2026-12-06; they were a light blue so
  they read against the dark background, owner, 2026-12-04).
- Dial: ring (open center, default), full or none, so the motion works can stay in view; white
  with Roman numerals and a railway track (owner, 2026-12-04). Details:
  [dial.md](docs/features/dial.md).

### Rules a step in any area can break

<!-- Filled in as the project grows: invariants that a change in one place can silently break
elsewhere, each with the test that guards it. -->

- Meshes must be closed and face outwards: the renderer culls back faces, so an open or inverted
  mesh shows holes. Guarded by `WheelShapeTests`, `ExtrusionTests` and `TurnedShapeTests`
  (closed edges, positive volume).
- Parts must keep clear of each other and meshing teeth must interlock (going train, motion
  works, hands): moving an axis, a height or a tooth count can break it. Guarded by
  `TrainClearanceTests` and `GoingTrainTests.meshingWheelsSitAtTheSumOfTheirPitchRadii`, which
  go through `Watch.parts` and `Watch.meshings` (the 6497's calibre): a new part or mesh must be
  in its calibre's lists.
- A hand points at 12 only through its `mountingAngle` (a quarter turn plus the dial's angle, less its arbor's phase):
  guarded by `HandTests.handsAreMountedToPointAtTwelve`.
- The escape wheel's lock depends on the stones' corners, the bankings, `ClubTooth.eta6497`,
  `Escapement.lockedToeAngle` and the escape arbor's phase: changing any of them can make the
  wheel rest off a locking face or cut a stone. Guarded by
  `EscapementTests.wheelRestsOnALockingFaceAtEachBanking` and `EscapementClearanceTests`.
- The impulse pin's radius, `Balance.restAngle`, the bankings and the horns' shape fit
  together: changing one can leave the fork short of a banking or the pin cutting a horn.
  Guarded by `BalanceTests.impulsePinCarriesTheForkFromBankingToBanking` and
  `BalanceClearanceTests.balanceNeverCutsIntoTheFork`.
- A new part on another arbor at the hairspring's heights (z 0.3 … 0.55) must keep clear of it:
  it isn't a `TrainPart`, so `TrainClearanceTests` doesn't see it. Guarded by
  `BalanceClearanceTests.nothingReachesIntoTheHairspring`.
- A moving part added, moved or resized must clear the plates and bridges: guarded by
  `FrameClearanceTests` (turning parts as the discs they sweep, the fork by its outlines). A
  moving part that isn't a `TrainPart` (as the hairspring) must be added to that test by hand.
- A fixed part goes in `Frame.parts`, so it shows and hides with Movement → Frame and the clearance
  tests see it; an arbor moved or thickened must still fit its jewels' holes. Guarded by
  `FrameFittingTests` (jewels on each pivot, fittings in empty holes, screws on their bridges).
  A screw's `bridge` must name its bridge's `FramePart` exactly
  (`screwHeadsRestOnTheirBridges`).
- Draw a frame from one `Calibre.pose(at:)`: asking each part's angle separately repeats the
  escapement's search per part and stalls frames during a beat. Not guarded by a test: the
  control channel's `frames` shows it by hand (`prepare-slowest-ms`).
- A calibre checks its own data when built (`Calibre.init`; the list is in
  [calibres.md](docs/features/calibres.md)): frames, arbors, parts, the hairspring's frame with
  the balance's, the dial and hands turned by `dialAngle`. A broken calibre stops the
  app at start-up with a message. `CalibreTests` covers the 6497's placement.
- `MovementScene` does each part's own turn in single precision, as before the frame tree; doing
  it in double changes edge pixels (step 6d). Each drawn part must stay where
  `Calibre.transform` puts it: guarded by `MovementSceneTests` (within 1e-4, because the escape
  arbor's angle arrives unreduced: `docs/tweaks.md`).
- The direction-to-image mapping in `EnvironmentMapping.h` (the shader files that include it, directly or through `StudioLight.h`) must match
  `StudioEnvironment.irradianceTerms` in Swift, or the diffuse light turns away from the reflections.
  Not guarded by a test (`MaterialTests` checks the Swift side only).
- `FrameUniforms` and `DrawUniforms` (in `FrameRenderer.swift`) and the
  vertex layout in `GPUMesh` (stride 24, position then normal, which the acceleration structures
  also read) must match `MeshShading.h`, `InstanceData`, `MeshReference` and `TraceUniforms`
  (Swift) must match `RayTracing.metal`, `MotionUniforms` must match `Motion.h`, `ToneUniforms` (in `FrameRenderer.swift`) must match `Shaders.metal`,
  `AntialiasingUniforms` and `StillSampleUniforms` must match `Antialiasing.metal`, `AccumulationUniforms` must match
  `Accumulation.metal`, `OcclusionUniforms` must match `AmbientOcclusion.metal` (each Swift
  struct is in the file of its pass: `grep -rn "struct .*Uniforms" Sources`),
  `SweptCylinder` (Swift) must match `RayTracing.metal`'s,
  `ShadowLight` and `ShadowUniforms` (Swift, in `ShadowMaps.swift`) must match `CastShadows.h`,
  and `ShadowLights.count` its `SHADOW_LIGHT_COUNT`,
  `DepthOfFieldUniforms` (Swift, in `DepthOfField.swift`) must match `DepthOfField.h` (which
  `Shaders.metal` also includes, for the tone-mapping pass), and
  `PrefilterParameters` in `StudioEnvironment.swift` must match `Environment.metal`.
  Guarded by `LayoutCheckTests` (sizes and field offsets, through the `layoutOf…` kernel of the
  `.metal` file that defines or includes the struct: a new twin or field goes in both the
  kernel and the test). Texture and buffer indices, the G-buffer's order and the depth of
  field's `tileSize` (copied into `DepthOfField.swift`) are not: render tests catch gross
  mismatches.
- The two lightings must agree where nothing is in the way: a material rule changed in
  `Shaders.metal` alone, or the surface pass in `RayTracing.metal` alone, makes stills and the
  window differ. Shared rules live in `MeshShading.h`, the studio light in `StudioLight.h`.
  Guarded by `RayTracingTests.rayTracedLightMatchesTheStudioWhereNothingIsInTheWay` (and, for the
  plain and occluded studio light, `AmbientOcclusionTests.aLoneFloorKeepsTheStudioLight`).
- Window ray tracing and antialiased studio-lit frames match each part to last frame's by its
  place in the list (`FrameHistory`) for motion vectors, and only while the items' identities
  (`DrawItem.identity`) are last frame's in the same order. In a scene whose list changes, each
  item needs an identity of its own that stays with its part (the hairspring keeps one through its shape swaps). Guarded by
  `FrameHistoryTests` and `MovementSceneTests.eachPartKeepsItsOwnIdentity`.
- Metal's ray intersector calls the meshes' front faces clockwise (the rasterizer calls them
  counterclockwise); the other setting makes rays hit the inside of each part's far face, which
  spoils reflections but not shadows. Guarded by
  `RayTracingTests.aPolishedFloorReflectsAPartBesideIt`.
- A machined finish is laid out in the part's own frame and only on faces flat in it: the
  bridges' Côtes run on across them only because they are all drawn in the main plate's frame,
  and a wheel's graining is centered on its frame's origin (or `FramePart.wheelCenter`). The
  surface pass and the tracer must work out the same grooves (`brushing` and
  `specularDirection` in `MeshShading.h`). Guarded by `FinishTests`, `FinishAssignmentTests`
  and `RayTracingTests.finishedFloorsMatchTheStudioFromAnAngle`.
- Blued steel's film lies on a shader constant, `steelUnderFilm` in `MeshShading.h`, which
  must equal `Material.steel` in linear RGB; the ray tracing reads the visible surface's film
  thickness from the alpha of the G-buffer's diffuse color, so nothing else may use that alpha
  (MetalFX gets the same image as its diffuse albedo; it looked right with a blued screw).
  The agreement is guarded by `RayTracingTests` (blued floors), the constant's match by
  `LayoutCheckTests`.
- A clear part (ruby) is one with `Material.isClear` (the shaders' `isClear`, one rule; one
  written-out copy in `throughClearPart`, `docs/tweaks.md`). It puts its absorption in the
  G-buffer's diffuse color and −1 − fluorescence in its alpha (negative marks it clear); shadow
  rays skip clear parts by instance mask (`SceneAccelerationStructures.opaqueMask`,
  `opaqueParts` in `RayTracing.metal`, their match guarded by `LayoutCheckTests`), so a new mask
  bit must keep opaque parts on bit 0. The studio-lit picture draws clear parts opaque, so the
  two lightings disagree on them by design. A clear part must have no faces inside it (the
  tracer takes each for the ruby's edge): a ruby frame part is turned (`FramePart.Turning`),
  and `Calibre.init` refuses one stacked from slabs. Guarded by `RubyRefractionTests` and
  `TurnedShapeTests`.
- Every studio-lit window pass with antialiasing draws through `surfaceVertex` and writes
  motion vectors and depths (`LightWithMotion` in `Motion.h`) in the formats the ray-traced
  G-buffer uses, since one resolve reads both; a new studio-lit fragment for the window needs a
  motion variant. Stills of both lightings use the same 16 points (`Supersampling`), which the
  "ray tracing matches the studio" tests rely on. Guarded by `AntialiasingTests` and
  `RayTracingTests`.
- Shading that widens roughness (`filteredRoughness`) must be done the same way in the studio
  pass and the ray-traced surface pass, which stores it for the tracing. Guarded by
  `AntialiasingTests.curvedPolishedPartsMatchTheStudio`.
- A new GPU pass in a window frame makes its encoder through the `MTLCommandBuffer` methods in
  `PassTimer.swift`, with a `GPUPass` of its own, or the control channel's pass times leave it
  out. Not guarded by a test (`PassTimerTests` checks the passes that exist). MetalFX's scaler
  and denoiser make their own encoders, so they are in no pass (step 14a).
- A new menu setting needs its key in `ViewSettings` (with its default), an option in
  `ControlOption` and its get and set in `RemoteControl`, or the control channel can't reach
  it. Not guarded by a test (`ControlCommandTests` only checks the options that exist).
- In a ray-traced still, a command buffer that draws the surfaces again (or does other raster
  work) between batches must be committed only after the last batch's command buffer has
  finished: overlapping, a batch's rays now and then find nothing or hang the GPU, and Metal's
  hazard tracking doesn't prevent it. Guarded by
  `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime`.
- Shading must not make a value that isn't finite: the accumulation and the tracer drop one and
  count it, so the picture stays clean while the fault hides. Guarded by
  `BadPathTests` (no dropped path on the whole movement) and `AccumulationTests`. A shader test
  for a bad value uses `isFinite` from `Finite.h`: fast math may drop `isnan` and `isinf`.
- The lamps' shadows rest on three things matching (step 13a): `lampPrefiltered` made by the
  same prefiltering as `prefiltered` (so the rest is their difference), the lamps' weights
  (`blurKernel`) following the stored blur levels (roughness i / 5) and Karis's cosine
  weighting in `Environment.metal`, and the lamp pixels' running sum matching `lampLight`'s
  look-up. A change to the prefiltering or its levels must change them too, or closed gaps turn
  light or black. Guarded by `LampShadowTests.aClosedGapIsAsDarkWithLampShadows`.
- Cast shadows without ray tracing take each shadow light's share from the whole studio's light
  and give it back as far as its map lets it reach (and the strength allows), so in the open the sum is the light without
  shadows: each light's prefiltered image must be made exactly as `prefiltered` is
  (`StudioEnvironment.prefilter`) and its irradiance terms by the same basis
  (`irradianceTerms(of:)`). Every studio-lit fragment function takes the function constant
  `castShadows` and is specialized through `ShadowMaps.studioFunction` (Metal refuses one left
  unset). Guarded by `ShadowMapTests.anOpenFloorKeepsItsLight` and `ShadowLightTests`.
- Long accumulation (step 14b-2) assumes a pixel's light changes only when the camera moves, a
  material changes, or a part whose transform or mesh changed turns within its own cylinder
  round its Z axis (`SweptCylinder`). A part that slides or tilts must get another swept shape,
  guarded by `MovementSceneTests.movingPartsOnlyTurnAboutTheirOwnAxes`; anything else that
  changes the light must set the accumulation's `sceneChanged`, or still parts keep seconds of
  the old light. The studio's turn does (`LiveRayTracingTests.aTurningLightKeepsTheHistoryShort`);
  a new light source would need its own.
- Every lighting reads the studio through `inStudio`/`fromStudio` (`MeshShading.h`) and the
  shadow maps through `StudioTurn` (Swift); a new studio look-up that skips them, or turns by
  `environmentTurn` alone, falls behind Lighting → Moving Light. Guarded by
  `StudioTurnTests.turningEverythingTogetherChangesNothing`.
- A video frame and a still are drawn by the one `RenderCommand.frame`, and each frame's moment
  and camera come from its number (`Movie.time(atFrame:)`, `camera(atFrame:)`), never added up.
  A new `--render` option reaches `--video` only through `RenderCommand.Options` and `frame`.
  Guarded by `MovieTests.aFrameLooksLikeTheStill` and `VideoCommandTests`. The sheet and the
  control channel's `video` make their `Movie` only through `VideoExportChoices.movie(from:output:)`
  (guarded by `VideoExportChoicesTests.theSheetMakesWhatTheCommandLineMakes`), and an offscreen
  still drawn between window frames waits for them first (`FrameRenderer.waitUntilIdle`; not
  guarded by a test).
- Anything at the dial's heights (z −2.83 … −2.45) must pass through a dial hole, and printing
  laid out from the dial side must be mirrored into world coordinates (+X is on the left seen
  from the dial). Guarded by `DialShapeTests`.

### Owner decided: ask before changing

- View: free orbit, the dial side showing the hands and the back showing the train (owner,
  2026-12-04).
- macOS 27 or later only; Apple silicon M3 or later (owner, 2026-12-04).
- Releases are notarized: a GitHub Release per version tag, with `Lepine-<tag>.zip` made by
  `scripts/make-release.sh` (Developer ID, notarized through an App Store Connect API key saved
  in the keychain as `lepine-notary`, never in the repository) (owner, 2026-12-06).
- The version is written once, `AboutPanel.version`; `scripts/make-app.sh` reads it, and the
  app icon is rendered by the app when the bundle is made, never committed (step 8b).
- A normal window app; US spelling (owner, 2026-12-04), except "calibre", the watch trade's
  word (owner, 2026-12-05).
- MIT license, public repository (owner, 2026-12-04).
- No case around the movement in Part 1 (owner, 2026-12-04).

## Owner's direction

"An open pocket-watch movement in brass, steel and sapphire, every wheel turning in real time and
showing the actual time." References: glclock, Steen Winther's ETA 6497 on GrabCAD, Bartosz
Ciechanowski's Mechanical Watch article.

## Open questions

- Tooth counts come from one secondary source (horology-student.org). ETA's CT 6497-2
  (`reference/eta/`) confirms the 21,600 A/h rate they give, but lists no tooth counts. The
  motion works' counts are the CAD model's, confirmed by one forum diagram (Watch Repair Talk).
  The winding works' (ratchet 56, crown wheel 35) are the CAD model's alone.

## Known limits

Each feature page lists its own; none yet that cuts across features.

## Workflow changes to upstream

Changes to how we work that aren't specific to this project, to copy back into
`dk-notice/claude-project-template`. Delete a line once it's been copied.

- Docs for a step: record what the owner wished for or noticed after the merge, and the advice
  given, in the ideas, bugs or tweaks list before the session ends (`docs/howto.md`, "Project
  additions"). Could live in the shared wrap-up step instead.

## Where things are

| Doc | Holds |
|---|---|
| `docs/plan.md` | Finished steps, the current batch, later batches |
| `docs/features/` | One page per feature, with its Decisions |
| `docs/how-it-works.md` | Terms, folders, layers |
| `docs/howto.md` | Building, testing, checking it works, docs for a step, undoing a step, batch-end checks |
| `docs/testing.md` | What's tested and what isn't |
| `docs/ideas.md`, `docs/bugs.md`, `docs/tweaks.md` | Parked ideas, known bugs, tiny changes |
| `ASSETS.md` | Outside sources, their licenses, what's committed and what's local only |
| `reference/` (not in git) | GrabCAD models (measuring), ETA's CT 6497-2 (`reference/eta/`), glclock, the owner's research brief (`reference/research/`) |

## Machine setup

- Owner's machine: MacBook Pro, M4 Max, 64 GB, macOS 27.0.
- Xcode 27.2 (Swift 6.4.2), selected with `xcode-select` at `/Applications/Xcode.app`.
- Metal toolchain installed (`xcrun metal --version` prints a version). On a fresh machine it may
  need downloading: Xcode → Settings → Components.
- `gh` signed in to GitHub as `dk-notice`.
- `reference/grabcad/` holds the two GrabCAD downloads (`ASSETS.md`); a fresh clone needs them
  downloaded again by hand.

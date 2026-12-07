# State

Updated: 2026-12-06 (step 12b, the best the GPU can do)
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

- Part 1 is done: `main` is tagged `v1.0` (step 8c, 2026-12-06; 8a skipped, owner), and
  published as a GitHub Release with a notarized app (`docs/howto.md`, "Releasing a version").
  Part 2's
  order is agreed (owner, 2026-12-06): batch v1.1 "Camera and performance" (steps 9–12), then
  v1.2 "Light and shadow" (13–17), then outlines (`docs/plan.md`, "Part 2 order"). Steps 9
  (panning), 10 (control channel), 11a (frame rate and frame timing) and 11b (measuring tools,
  then the measurements: [performance.md](docs/features/performance.md)) are done. Step 12 is
  split (owner, 2026-12-06): 12-1 (hardening), 12-2 (jewel surfaces), 12-3 (not-a-number
  samples: the green patches fixed) and 12b (View → Ray Tracing Paths, filling the GPU) are
  done. Batch v1.1's steps are all built: next its batch-end checks (`docs/howto.md`), then tag
  `v1.1`, then the owner uses it and re-reads batch v1.2 with Claude.
- What 11b-2 and 12b found that steers 14: Fill the GPU settles on 1, 3 and 8 paths a pixel at
  120, 60 and 30 fps full screen (41–45 W); settling still takes 36–57 frames whatever the paths
  (likely the accumulation's 32-frame cap, `TemporalAccumulation.maxFrames`; not tested), and
  every frame counts alike in the accumulation whatever its paths (`docs/ideas.md`).
  Re-measure with `scripts/measure-performance.py`.
- GPU hangs now and then while drawing ray-traced frames (`docs/bugs.md`); step 12-3 showed
  not-a-number rays weren't the cause. A measurement that sees one (`failed` or `bad-paths`
  above 0 in `frames`; `scripts/measure-performance.py` marks the row `!`) is taken again. Keep
  the display awake while measuring (`docs/howto.md`, "Checking it works").
- No CI (owner, 2026-12-05): `scripts/test.sh` on the Mac before each merge is the check
  ([testing.md](docs/testing.md#no-ci)).
- What the app shows, feature by feature: [docs/features/README.md](docs/features/README.md)
  and the README. How to build, run and check it (including desktop control of
  `build/Lepine.app`): `docs/howto.md`. Reference images and approving new ones: `docs/howto.md`,
  "Writing a test". The running window can be driven and measured by text with `--control`
  ([control-channel.md](docs/features/control-channel.md)); `docs/howto.md`, "Checking it works".
- The older 6497 names (`Watch`, `GoingTrain.angle`, …) and what a second calibre needs:
  [calibres.md](docs/features/calibres.md).

### Part 1 is done when (owner, 2026-12-04)

- Lepine runs as a Mac window app on macOS 27, with full-screen mode.
- It shows an ETA 6497-style movement: going train, escapement and balance, motion works and
  hands, plates and bridges, jewels and winding wheels. One movement only: the ETA 6498 and a
  Movement menu were taken out of Part 1 (owner, 2026-12-05).
- The hands show local time, correct to the second, and stay correct over hours of running.
- Every part turns at its true rate; the balance beats 21,600 times an hour (the 6497-2, owner,
  2026-12-04; was 18,000 for the 6497-1).
- Drag to orbit (dial side and back), scroll to zoom.
- Brass, steel and ruby look convincing full-screen.
- Smooth at 120 Hz on the owner's M4 Max (as measured in step 7d-2; step 8a skipped:
  `docs/plan.md`, step 8).
- Tests pass, docs are current, `main` is tagged `v1.0`.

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
  Step 7 is split so a good-looking non-ray-traced version (7a) always exists to fall back to.
- Lighting is image-based from Poly Haven's "Studio Small 09" (2k, CC0, committed), not lights
  placed in code; plates and bridges rhodium-plated (silver) with gilt wheels (owner,
  2026-12-05). Details and reasons: [materials-and-lighting.md](docs/features/materials-and-lighting.md).
- Antialiasing: temporal in the window (not after MetalFX or Denoiser → None), supersampled at
  16 points a pixel in stills, plus geometric specular antialiasing; on by default, View →
  Antialiasing to compare (owner approved the plan, 2026-12-06). Details:
  [antialiasing.md](docs/features/antialiasing.md).
- Ray-traced rubies are clear, with an estimated red fluorescence, colored to match Panerai
  jewels; the studio-lit picture keeps them opaque (owner, 2026-12-06). Details:
  [ruby.md](docs/features/ruby.md).
- Machined finishes as a decorated 6497 (Côtes de Genève on bridges, perlage on the plate,
  circular graining on the wheels), each switched in View → Finishes, all on by default (owner,
  2026-12-05); drawn as grooves worked out per pixel, not textures. Details:
  [finishes.md](docs/features/finishes.md).
- Ray tracing: stills average 256 samples a pixel (7b-1); the window traces one a pixel at full
  resolution and cleans up the grain by temporal accumulation by default, MetalFX's denoiser or
  none being View-menu choices (MetalFX took 13 to 25 ms a frame and softened the picture);
  `--ray-tracing off` and View → Ray Tracing keep a non-ray-traced fallback (owner,
  2026-12-05). How it works: [ray-tracing.md](docs/features/ray-tracing.md).
- Quality goals (owner, 2026-12-06): image quality first; by default the window uses all the
  GPU it has, so it improves on faster GPUs without a code change; every effect stays a
  View-menu switch; View → Frame Rate 120 / 60 / 30. Reasons: `docs/plan.md`, batch v1.1.
- View → Ray Tracing Paths fills the GPU at every frame rate by default; One a Frame is the
  way to save power (owner, 2026-12-06, step 12b). How it decides:
  [performance.md](docs/features/performance.md), "How Fill the GPU decides".
- Without ray tracing the picture should look as good as possible, because ray tracing ran the
  fans: screen-space ambient occlusion, on by default with ray tracing off; ray tracing stays the
  window's default (owner, 2026-12-06, after seeing the timings). Per-effect
  ray-tracing switches and still parts sharpening over time are parked in `docs/ideas.md`
  (step 7b-3; [ambient-occlusion.md](docs/features/ambient-occlusion.md)).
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
- Slow motion (View → Speed, owner agreed 2026-12-05) is the App's clock running slower from the
  moment chosen; Movement still only takes a time, and real time is shown again on return.
- Measured numbers come from `scripts/measure-cad.py` (the GrabCAD model's VRML export), and
  only numbers are copied into the code (step 3; motion works added in step 4a).
- Dial layout: 12 o'clock towards the crown (+Y), small seconds at 6: the open-face pocket-watch
  layout (owner, 2026-12-04). Breguet hour and minute hands (owner, 2026-12-04). The hands are
  deep blued steel like the screws and hairspring (owner, 2026-12-06; they were a light blue so
  they read against the dark background, owner, 2026-12-04).
- Dial: ring (open center, default), full or none, so the motion works can stay in view; white
  with Roman numerals and a railway track (owner, 2026-12-04). Details:
  [dial.md](docs/features/dial.md).
- When a fact is uncertain (a spec, a count), look it up online first and use it if a source is
  convincing; ask the owner only for decisions or conflicting sources (owner, 2026-12-04).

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
- A fixed part goes in `Frame.parts`, so it shows and hides with View → Frame and the clearance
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
  out. Not guarded by a test (`PassTimerTests` checks the passes that exist).
- A new View-menu setting needs its key in `ViewSettings` (with its default), an option in
  `ControlOption` and its get and set in `RemoteControl`, or the control channel can't reach
  it. Not guarded by a test (`ControlCommandTests` only checks the options that exist).
- Shading must not make a value that isn't finite: the accumulation and the tracer drop one and
  count it, so the picture stays clean while the fault hides. Guarded by
  `BadPathTests` (no dropped path on the whole movement) and `AccumulationTests`. A shader test
  for a bad value uses `isFinite` from `Finite.h`: fast math may drop `isnan` and `isinf`.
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

# State

Updated: 2026-12-06 (step 8b done; step 8c is next)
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

- Part 1 (`docs/plan.md`), steps 1–8. Steps 1–7 and 8b (About panel, version 1.0, app icon,
  README screenshots) are done; 8a (smooth motion and a frame-time check) was skipped (owner,
  2026-12-06) and parked in `docs/ideas.md`. Step 8c is next: the batch-end checks
  (`docs/howto.md`), the owner re-approving the reference images, then the `v1.0` tag. Better
  shadows without ray tracing wait for Part 2 (`docs/plan.md`, step 8). At full screen
  ray-traced, every depth-of-field setting fits 120 Hz but f/4 (about 14 ms a frame), accepted
  (owner, 2026-12-06).
  Large green patches appeared once in the window while switching apertures and could not be
  made to appear again ([depth-of-field.md](docs/features/depth-of-field.md), Known limits): if
  they return, View → Depth of Field → Off tells whether depth of field (gone at once) or a
  frame-to-frame history (fades or stays) holds them. Open question for the owner after 7b-3:
  whether the window's default becomes ray tracing off (ambient occlusion, about half the GPU
  time) to keep the Mac cool; ray tracing stays the default until they decide. With it off the
  rubies are opaque: refraction is ray-traced only. Step 6e (the ETA 6498 and a Movement menu) moved
  to `docs/ideas.md`: no second movement until the 6497 and the app's features are complete
  (owner, 2026-12-05).
- No CI (owner, 2026-12-05): `ci.yml` is deleted; `scripts/test.sh` on the Mac before each merge
  is the check ([testing.md](docs/testing.md#no-ci)). A new suite that renders still goes in
  `scripts/gpu-tests.txt`, for `--no-gpu`.
- The movement is `Calibre.eta6497` ([calibres.md](docs/features/calibres.md)); the older names
  (`Watch`, `GoingTrain.angle`, …) still work and mean the 6497; the tests still use them (moving
  them is part of the second-calibre idea in `docs/ideas.md`). The winding works and regulator (`WindingWorks`, `Regulator`)
  are 6497 parts reached through `Frame.parts` and place themselves from `Balance.axis` and the
  barrel's axis, like the jewels; a second calibre needs its own lists.
- The app shows the going train, the balance with its breathing hairspring driving the pallet
  fork ([balance.md](docs/features/balance.md)), the fork stepping the escape wheel at each beat
  ([escapement.md](docs/features/escapement.md)), the motion works, three hands showing local
  time and a dial (ring by default, full or none: View → Dial or `--dial`), and the main plate
  and bridges with their jewels, shock settings, screws, winding works, stud and regulator
  ([frame.md](docs/features/frame.md); View → Frame or `--frame off` hides them), with Côtes de
  Genève on the bridges, perlage on the plate and circular graining on the wheels
  ([finishes.md](docs/features/finishes.md); View → Finishes, `--finishes`), blued steel
  screws, hands and hairspring ([blued-steel.md](docs/features/blued-steel.md)), clear ruby
  jewels with a red fluorescent glow when ray-traced ([ruby.md](docs/features/ruby.md)), all in
  physically based materials lit by a photographed studio
  ([materials-and-lighting.md](docs/features/materials-and-lighting.md)), ray-traced in the
  window and in `--render`, so parts reflect and shadow each other
  ([ray-tracing.md](docs/features/ray-tracing.md); View → Ray Tracing and View → Denoiser,
  `--ray-tracing window` renders as the window does and prints GPU time per frame), or, with ray
  tracing off, with screen-space ambient occlusion
  ([ambient-occlusion.md](docs/features/ambient-occlusion.md); View → Ambient Occlusion,
  `--ambient-occlusion`), with antialiased edges
  ([antialiasing.md](docs/features/antialiasing.md); View → Antialiasing, `--antialiasing`), and
  optionally a macro lens's depth of field ([depth-of-field.md](docs/features/depth-of-field.md);
  View → Depth of Field, `--depth-of-field`); drag to orbit,
  scroll or pinch to zoom; View → Speed for slow motion; View → Show Statistics for fps and
  GPU time a frame, to compare the lightings' cost
  ([app-and-render.md](docs/features/app-and-render.md#statistics-overlay)). Run: `swift build -c release`, then
  `.build/release/Lepine`; or `scripts/make-app.sh`, then `open build/Lepine.app`, which
  desktop-control tools can drive (menus, drag, scroll, window captures), so Claude can check the
  window itself (`docs/howto.md`, "Checking it works").
- Reference images (`Tests/AppTests/References/`) show the whole scene, ray-traced (plus
  `back-ring-studio`, the plain 7a light, and `back-ring-occlusion`, the window's look with ray
  tracing off, rendered as `--render` does: the last of a run of window frames), all with depth
  of field off. A change that alters them: show the owner the new images before replacing the
  stored ones (`scripts/render-references.sh`).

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
- Smooth at 120 Hz on the owner's M4 Max. (Step 8a, the work to remove a balance judder of a
  few milliseconds and to measure frame times over a minute, was skipped by the owner,
  2026-12-06: this stands as View → Show Statistics measured it in step 7d-2.)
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
- Without ray tracing the picture should look as good as possible, because ray tracing ran the
  fans: screen-space ambient occlusion, on by default with ray tracing off; ray tracing stays the
  window's default until the owner has seen it and the timings (owner, 2026-12-05). Per-effect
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
  mesh shows holes. Guarded by `WheelShapeTests` and `ExtrusionTests` (closed edges, positive
  volume).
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
  escapement's search per part and stalls frames during a beat. Not guarded by a test (a frame
  check is parked in `docs/ideas.md`, "Smooth motion at 120 Hz").
- A calibre checks its own data when built (`Calibre.init`; the list is in
  [calibres.md](docs/features/calibres.md)): frames, arbors, parts, the hairspring's frame with
  the balance's, the dial and hands turned by `dialAngle`. A broken calibre stops the
  app at start-up with a message. `CalibreTests` covers the 6497's placement.
- `MovementScene` does each part's own turn in single precision, as before the frame tree; doing
  it in double changes edge pixels (step 6d). Not guarded by a test: the reference images
  tolerate such changes.
- The direction-to-image mapping in `EnvironmentMapping.h` (all three shader files) must match
  `StudioEnvironment.irradianceTerms` in Swift, or the diffuse light turns away from the reflections.
  Not guarded by a test (`MaterialTests` checks the Swift side only).
- The uniform structs in `FrameRenderer.swift` (with `ToneUniforms` in `Shaders.metal`) and the
  vertex layout in `GPUMesh` (stride 24, position then normal, which the acceleration structures
  also read) must match `MeshShading.h`, `InstanceData`, `MeshReference` and `TraceUniforms`
  (Swift) must match `RayTracing.metal`, `MotionUniforms` must match `Motion.h`,
  `AntialiasingUniforms` and `StillSampleUniforms` must match `Antialiasing.metal`, `AccumulationUniforms` must match
  `Accumulation.metal`, `OcclusionUniforms` must match `AmbientOcclusion.metal`,
  `DepthOfFieldUniforms` (Swift, in `DepthOfField.swift`) must match `DepthOfField.h` (which
  `Shaders.metal` also includes, for the tone-mapping pass), and
  `PrefilterParameters` in `StudioEnvironment.swift` must match `Environment.metal`.
  `OffscreenImageTests.meshIsDrawnWhereTheCameraSeesIt` catches a gross mismatch only;
  `ReferenceImageTests` catches subtler ones.
- The two lightings must agree where nothing is in the way: a material rule changed in
  `Shaders.metal` alone, or the surface pass in `RayTracing.metal` alone, makes stills and the
  window differ. Shared rules live in `MeshShading.h`, the studio light in `StudioLight.h`.
  Guarded by `RayTracingTests.rayTracedLightMatchesTheStudioWhereNothingIsInTheWay` (and, for the
  plain and occluded studio light, `AmbientOcclusionTests.aLoneFloorKeepsTheStudioLight`).
- The scene's item list must keep its order from frame to frame: window ray tracing and
  antialiased studio-lit frames match each part to last frame's by its place in the list
  (`FrameHistory`) for motion vectors; a change of
  length starts the history again, a reordering of the same length would not. Not guarded by a
  test.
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
  The agreement is guarded by `RayTracingTests` (blued floors); the constant's match is not.
- A clear part (ruby) puts its absorption in the G-buffer's diffuse color and −1 − fluorescence
  in its alpha (negative marks it clear); shadow rays skip clear parts by instance mask
  (`SceneAccelerationStructures.opaqueMask`, `opaqueParts` in `RayTracing.metal`), so a new mask
  bit must keep opaque parts on bit 0. The studio-lit picture draws clear parts opaque, so the
  two lightings disagree on them by design. Guarded by `RubyRefractionTests`.
- Every studio-lit window pass with antialiasing draws through `surfaceVertex` and writes
  motion vectors and depths (`LightWithMotion` in `Motion.h`) in the formats the ray-traced
  G-buffer uses, since one resolve reads both; a new studio-lit fragment for the window needs a
  motion variant. Stills of both lightings use the same 16 points (`Supersampling`), which the
  "ray tracing matches the studio" tests rely on. Guarded by `AntialiasingTests` and
  `RayTracingTests`.
- Shading that widens roughness (`filteredRoughness`) must be done the same way in the studio
  pass and the ray-traced surface pass, which stores it for the tracing. Guarded by
  `AntialiasingTests.curvedPolishedPartsMatchTheStudio`.
- Anything at the dial's heights (z −2.83 … −2.45) must pass through a dial hole, and printing
  laid out from the dial side must be mirrored into world coordinates (+X is on the left seen
  from the dial). Guarded by `DialShapeTests`.

### Owner decided: ask before changing

- View: free orbit, the dial side showing the hands and the back showing the train (owner,
  2026-12-04).
- macOS 27 or later only; Apple silicon M3 or later (owner, 2026-12-04).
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

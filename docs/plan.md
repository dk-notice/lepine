# Build plan

What gets built, in order. Each step ends with something the owner can see or try (or a measured
result), committed. Finished steps are listed in the table below. How each feature works now, how
it was checked and why it is built that way (its "Decisions") is on its page in
`docs/features/`; the detail of a step is in its merge commit (`git log --grep "^Step 7:"`).

**Status:** Part 1; steps 1–6, 7a, 7b-1 to 7b-3, 7c and 7d-1 done; step 7d-2 is next.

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
| 7d-1 | Clean edges: stills supersampled at 16 points a pixel (ray-traced stills a share of paths at each), temporal antialiasing in window frames (jittered camera, history through motion vectors clipped to the neighbors) in every lighting but MetalFX, which smooths edges itself, and Denoiser → None, kept raw); stills supersampled (each batch of samples drawn at its own
  point in the pixel); geometric specular antialiasing against sparkle on curved polished parts;
  View → Antialiasing and `--antialiasing` to compare.
- **7d-2 — Depth of field, then the 120 Hz check** with everything on (depth of field adds GPU
  time, so the check comes last).

### 8 — Polish and v1.0

Steady 120 frames per second on a ProMotion display, full-screen mode, an About window with
credits, README screenshots. Batch-end checks (`docs/howto.md`), then tag `v1.0`. Result: the
finished first version. Tests: frame-time check over a minute of running; all reference images
re-approved by the owner.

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

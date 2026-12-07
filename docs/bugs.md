# Bugs

<!-- template:start intro -->
Known faults that are not fixed yet. A small one can be fixed in a `/light-step` session; a
bigger one gets a `/next-step` session of its own ("Kind of session" there). An entry says what
was seen, where and when, whether it has been reproduced, and a first guess at the cause. A
fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose are not
bugs: they are under "Known limits" on the feature's page in
[features/](features/).
<!-- template:end intro -->

- **Green patches in the ray-traced window** (seen twice: in step 7d-2 while switching depth of
  field, and 2026-12-06 after step 11a with depth of field off, frame off, ray tracing with
  accumulation and antialiasing on, window 4080 × 2422; not reproduced on demand). The top-left
  part of the dial ring, the two wheels at the top left and a pinion turned green while keeping
  their shading; on the ring the green stops along a straight vertical and a straight
  horizontal line (screen space, not a part's outline), and the rest of the picture is right.
  The owner saw it bleed in over time, like grain settling in reverse (2026-12-06).
  Capture: `build/green.png` (local, not committed). First guess, from reading the code, not
  yet tested: one ray-traced sample came out not-a-number or infinite in some color channels and
  entered the accumulation's running mean (`Accumulation.metal`), which never washes a NaN out;
  each frame reads the four history pixels around a point, and a tap with weight 0 still adds
  0 × NaN = NaN, so it spreads to the pixels left of and above a bad one, within the same
  surface (the depth test), and rides along on turning wheels. The antialiasing pass then zeroes
  each bad channel (`lightAt`), so a pixel with bad red and blue shows its green. Fix to try: in
  the accumulation, treat a non-finite sample or history tap as no history and skip zero-weight
  taps; then find which surface makes the bad sample (ruby, blued film, a normal of zero
  length). Test: a planted NaN in the history is gone a frame later.

- **GPU hangs while drawing ray-traced frames** (found 2026-12-06, step 11b-1). Now and then a
  frame's command buffer fails with "Caused GPU Hang Error" (`kIOGPUCommandBufferCallbackErrorHang`)
  and the frames in flight with it are discarded. Seen in the window (3 in about 8 minutes, full
  window, ray tracing with accumulation, real time and stopped) and offscreen: 90 s of live
  ray-traced frames at 2560 × 1600 (a gilt floor under a matte roof, about 19,000 frames) gave 0
  to 14 failed buffers a run, on `main` as well as with step 11b's pass timing (`main`: 4, then
  0). Once, after many, macOS stopped running the app's GPU work: every frame failed (`frames`
  showed every frame "not shown", GPU time 0) and the window stayed white until relaunched. The
  window never sees these errors (`app-and-render.md`, "Errors while drawing a window frame go
  only to the system log"). First guess, not tested: a ray with a not-a-number direction or
  origin keeps the tracing kernel looping until the watchdog stops it; may share a cause with
  the green patches above. To try: check each command buffer's error in the window, then make
  the tracer refuse non-finite rays.

- **`LiveRayTracingTests.shadowsComeCloseToTheManySampleStill` fails now and then with MetalFX**
  (seen 2026-12-06, step 8b's merge; not reproduced). Once in a full `scripts/test.sh` run the
  MetalFX case came out 6.82 levels from the 1024-sample still against a limit of 6 (measured
  4.1 in step 7d-1); the suite alone passed 3 times and the full run 3 more times. First guess:
  MetalFX's denoiser isn't deterministic from run to run, or another suite running at the same
  time on the GPU changes its timing-dependent state.

- **`RubyRefractionTests.accumulatedRubyComesCloseToTheManySampleStill` fails now and then**
  (seen 2026-12-06, step 10's merge; not reproduced). Once in a full `scripts/test.sh` run on
  `main` it failed its limit of 6 levels (the log doesn't print the value); the suite alone then
  passed 3 times and the full run passed. Step 10 didn't touch ray tracing. First guess: like the
  MetalFX entry above, timing-dependent GPU state when suites run together.

- **`PassTimerTests.aRenderPassIsTimedByItsStages` fails now and then** (seen 2026-12-06, step
  12-2: 3 of 8 full or renderer runs on the branch, 1 of 3 full runs on `main`). It fails at
  `toneMapping < rayTracing`. First guess: the pass times are measured while other suites use the
  GPU at the same time, so a short pass can come out longer than the ray tracing.

- **`RubyRefractionTests.aClearPartTurnedAsTwoRingsRendersAsOne` failed once** (seen
  2026-12-06, step 12-2, in a run of the Movement, Geometry, ruby and reference suites
  together; not reproduced: 0.0 levels in the next 13 runs, alone and in full runs). The log
  doesn't keep the value. First guess: like the two ruby and MetalFX entries above, GPU work
  from suites running at the same time; GPU hangs were seen in the same runs.

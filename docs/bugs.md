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

- **Ray-traced jewels may have false surfaces inside them** (found 2026-12-06 by the v1.0
  code review, from reading the code; not seen in a picture). A frame part's mesh is one closed
  solid per slab (`FramePartShape`), and a hole jewel's oil sink and chamfer cuts split it into
  stacked slabs, so faces lie inside the ruby. Opaque parts never show them, but
  `throughClearPart` (`RayTracing.metal`) treats each as a ruby-to-air surface: beyond about 35°
  a mirror inside the jewel, otherwise a ray leaving the ruby early and skipping absorption.
  `RubyRefractionTests` uses single slabs only. Fix: mesh a frame part as one closed surface
  (only the exposed rings where slabs step), with a test that a two-slab clear block renders as
  a one-slab one.


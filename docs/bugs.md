# Bugs

<!-- template:start intro -->
Known faults that are not fixed yet. A small one can be fixed in a `/light-step` session; a
bigger one gets a `/next-step` session of its own ("Kind of session" there). An entry says what
was seen, where and when, whether it has been reproduced, and a first guess at the cause. A
fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose are not
bugs: they are under "Known limits" on the feature's page in
[features/](features/).
<!-- template:end intro -->

- **Ray-traced stills differ from the studio light by 3 levels at a lamp's edge on polished
  steel** (seen 2026-12-06, step 7c-2; reproduced). A floor of `Material.steel` at roughness
  0.15, seen straight down from 2 mm with a 90° lens as in `RayTracingTests`, renders up to 3
  levels (of 255) apart in a few pixels near (80, 28) of a 128 × 96 image, where the floor
  mirrors the edge of one of the studio's lamps; elsewhere it stays within 1, and at roughness
  0.05 the test's limit of 2 holds. First guess: the G-buffer keeps roughness as a half float
  (`r16Float`), which moves the blurred studio's level a little; at a sharp lamp edge that shows.

- **`LiveRayTracingTests.shadowsComeCloseToTheManySampleStill` fails now and then with MetalFX**
  (seen 2026-12-06, step 8b's merge; not reproduced). Once in a full `scripts/test.sh` run the
  MetalFX case came out 6.82 levels from the 1024-sample still against a limit of 6 (measured
  4.1 in step 7d-1); the suite alone passed 3 times and the full run 3 more times. First guess:
  MetalFX's denoiser isn't deterministic from run to run, or another suite running at the same
  time on the GPU changes its timing-dependent state.

- **Ray-traced jewels may have false surfaces inside them** (found 2026-12-06 by the v1.0
  code review, from reading the code; not seen in a picture). A frame part's mesh is one closed
  solid per slab (`FramePartShape`), and a hole jewel's oil sink and chamfer cuts split it into
  stacked slabs, so faces lie inside the ruby. Opaque parts never show them, but
  `throughClearPart` (`RayTracing.metal`) treats each as a ruby-to-air surface: beyond about 35°
  a mirror inside the jewel, otherwise a ray leaving the ruby early and skipping absorption.
  `RubyRefractionTests` uses single slabs only. Fix: mesh a frame part as one closed surface
  (only the exposed rings where slabs step), with a test that a two-slab clear block renders as
  a one-slab one.


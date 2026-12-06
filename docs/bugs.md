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

# Testing

## Running them

`scripts/test.sh` (all), with a suite or a single test as the argument; its header gives the
forms. The full log is `build/test.log`. How to write one: `docs/howto.md`, "Writing a test".

No tests exist yet: step 1 adds the first.

## Kinds of test

Planned, by the step that adds them (`docs/plan.md`):

- **Kinematics** (Movement, from step 1): the angle of each part at a given time. Gear ratios,
  one turn per hour for the center wheel and per minute for the fourth wheel, hand angles at
  fixed times and time zones, beats per second. Exact, fast, no GPU.
- **Layout** (Movement): from step 3, meshing wheels sit the sum of their pitch radii apart; from
  step 6, arbors line up with their jewels and parts don't overlap.
- **Geometry** (Geometry, from step 2): meshes have no gaps or bad values, the right tooth count,
  and the right size.
- **Rendering** (Renderer, from step 1): offscreen frames have the expected size; from step 4,
  reference images at fixed times and camera angles, compared within a tolerance.

## What each area's tests cover

Nothing yet.

## Opt-in tests

None yet. A frame-timing test is planned for step 8.

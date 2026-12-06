# Testing

## Running them

`scripts/test.sh` (all), with a suite or a single test as the argument; its header gives the
forms. The full log is `build/test.log`. How to write one: `docs/howto.md`, "Writing a test".

SwiftPM runs each test target as a separate run; `scripts/test.sh` adds up all of them.

`scripts/test.sh --no-gpu` skips the suites in `scripts/gpu-tests.txt` and names them in its
summary.

## CI on GitHub

Every push to `main` and every pull request runs `.github/workflows/ci.yml` on GitHub's
`xcode-27` runner (macOS 27, Xcode 27, Apple silicon). It installs the Metal compiler if the
runner lacks it, runs `scripts/test.sh --no-gpu` and `scripts/check-docs.py`, and keeps
`build/test.log` as a download when a run fails. It can also be started by hand on any branch:
`gh workflow run ci.yml --ref <branch>`. Results: the check mark beside each commit, the README's
badge, or `gh run list`.

Not covered by CI: the suites in `scripts/gpu-tests.txt` (now `ReferenceImageTests` and
`OffscreenImageTests`). Sessions run them on the Mac before every merge.

How it was checked:
- On the Mac, `scripts/test.sh --no-gpu` ran 97 tests and plain `scripts/test.sh` 101; the log of
  the first shows both GPU suites empty, and `--no-gpu OffscreenImageTests` fails as "no tests
  ran" (one-off, step 6b-2).
- The first run on `main` passed: 97 tests, docs check, 4 min 20 s in all; the runner's image
  already had the Metal compiler (one-off, step 6b-2).
- On a throwaway branch, one `WatchTimeTests` expectation broken on purpose turned the run red
  and `build/test.log` was kept. The same run tried `OffscreenImageTests` on GitHub: all three
  failed with "This Mac's GPU doesn't support Metal 3", so it stays on the list (one-off,
  step 6b-2).

Decisions:
- GPU suites are skipped by a written list, not by detecting a GPU at run time: a test that
  silently skips itself on the Mac would hide a broken renderer (step 6b-2).
- `ReferenceImageTests` stays off CI even if the runner could render: its stored images are exact
  to one Mac's GPU. GitHub's virtual GPU doesn't support Metal 3 anyway, so nothing that draws
  can run there (step 6b-2).

## Kinds of test

Planned, by the step that adds them (`docs/plan.md`):

- **Kinematics** (Movement, from step 1): the angle of each part at a given time. Gear ratios,
  one turn per hour for the center wheel and per minute for the fourth wheel, hand angles at
  fixed times and time zones, beats per second. Exact, fast, no GPU.
- **Layout** (Movement and Geometry): from step 3, meshing wheels sit the sum of their pitch radii
  apart, their teeth don't overlap, and other parts keep clear; from step 6, arbors line up with
  their holes in the plate and bridges and the frame doesn't overlap moving parts; from step 6b,
  each jeweled arbor turns in a jewel at each end and the jewels, settings and screws sit in
  empty holes.
- **Geometry** (Geometry, from step 2): meshes have no gaps or bad values, the right tooth count,
  and the right size.
- **Rendering** (Renderer, from step 1): offscreen frames have the expected size.
- **Reference images** (App, from step 4b): the whole scene at fixed times and camera angles,
  compared with stored images within a tolerance (`docs/howto.md`, "Writing a test").

## What each area's tests cover

- **Movement:** `WatchTimeTests`: the dial reading from a moment and a time zone (wall-clock
  time, midnight, two time zones, the day clocks go forward, wrapping into one day).
  `GoingTrainTests`: the train's timing (6 beats a second, center wheel once an hour, fourth
  wheel once a minute, 1° a beat, still between beats), directions, angles at a chosen time,
  meshing axes the sum of their pitch radii apart (motion works too), pitch radius = module ×
  teeth / 2. `MotionWorksTests`: the hour wheel once in 12 hours, the minute wheel once in 3,
  the hour wheel on the center axis. `HandTests`: hand angles at midnight, noon, 10:08:30, 3:00
  and 18:45, across a time-zone change, the hour and minute hands apart in height, each hand
  mounted to point at 12. `EscapementTests`: the balance's swing (6 passes through center a
  second, 280°), the train and fork moving only within ±22° of center, each beat ending exactly
  on a whole beat without a jump, the wheel resting on a locking face at each banking, the fork's
  bankings by beat, recoil and overshoot within bounds. `BalanceTests`: the impulse pin puts the
  fork on each banking at ±22° and sits in the notch through the lift; the hairspring held at
  the collet and the stud, its coils breathing without touching, the nearest of its shapes
  chosen. `FrameFittingTests`: 17 jewels (14 in the frame, the impulse pin and two pallet
  stones), a hole jewel below and above each jeweled arbor with the arbor clear of its hole, the
  balance's cap jewels just beyond its pivots, no plate, bridge or fitting reaching into a
  jewel, setting, screw, winding-works or regulator part, each screw head resting on its bridge.
  `WindingWorksTests`: the crown wheel's teeth in the ratchet's gaps and the click's finger in
  one, each 0.01 mm clear. `RegulatorTests`: the regulator pins either side of the hairspring at
  every shape drawn, without touching it, and its end in the stud. `CalibreTests`: the 6497's
  parts placed through the tree of frames where its arbors put them, the pose following the
  train and escapement, every arbor with a frame, a child frame carried round by a turning
  parent, a tilted frame turning about its own axis. The other Movement suites still test the
  6497 through its pre-calibre names (`Watch`, `GoingTrain`, …).
- **Geometry:** `WheelShapeTests`: for every wheel and pinion of the movement, the mesh is closed,
  has no bad values or slivers, holds its outline's area × thickness, has one tip per tooth and
  reaches from its root circle to its tips; all but the escape wheel's club teeth sit on their
  pitch circle. `EscapementClearanceTests`: through two beats, no part of the pallet fork cuts into
  the escape wheel or arbor (true outlines); at rest the locking stone holds a tooth and the
  other stands clear; the fork's pieces are closed solids. `BalanceClearanceTests`: through a
  whole swing no part of the balance cuts into the fork (true outlines), the guard pin stands
  close to the safety roller at each banking, nothing else reaches into the hairspring, and the
  balance's pieces and the hairspring are closed solids. `FlatOutlines.swift` holds the outline
  checks the clearance suites share. `TrainClearanceTests`: meshing teeth never overlap while turning and
  do reach into each other's gaps; parts of different arbors that don't mesh stay apart, and
  parts on one axis fit inside each other's holes (the fork against the escape arbor and the
  balance is left to `EscapementClearanceTests` and `BalanceClearanceTests`). `HandShapeTests`: each hand's mesh is closed
  and holds its outline's area × thickness; its tip is at its length, its outline symmetric,
  its ring and hub holes there.
  `DialShapeTests`: the ring and full plates are closed and hold their volume, every printing
  piece is closed, parts at the dial's heights pass through holes, printing sits on the plate,
  numerals stand at their hours and read the right way round from the dial. `LetteringTests`:
  the font is installed, cap height, centering, holes in "10" and "8".
  `FrameClearanceTests`: every turning part (as the disc it sweeps) and the hairspring (but for
  the stud and pins that hold it) clear the plate, bridges and everything set in them, the fork clears them across its swing by true outlines, each arbor turning
  in jewels has a hole in a slab below and one above, the frame's diameter and height against
  ETA's, and every slab is a closed solid following its region. `RegionContourTests`: a traced
  region's loops (outer and hole) each start at their lowest point, so tracing gives the same
  outlines on every run.
  `ExtrusionTests`: known shapes (a square with a hole, an L, two holes bridged through the same
  point) triangulate to their exact area and extrude into closed slabs. Shared checks are in
  `MeshChecks.swift`.
- **Renderer:** `OffscreenImageTests`: an offscreen frame has the requested size and the
  background's sRGB color; a mesh in view is drawn lit and the corners stay background.
- **App:** `ReferenceImageTests`: the scene at 10:08:30 from the dial side with each dial style
  and from the back with and without the frame, against `Tests/AppTests/References/`.
  `RenderCommandTests`: `--dial`, `--view` and `--frame` parsing. `WatchClockTests`: slow motion runs at its fraction from when it was
  chosen, and real time again shows the real time. The window, the menu, the orbit camera and the rest of `--render`'s options are
  checked by running them ([app-and-render.md](features/app-and-render.md)).
  The stored images are this machine's; another GPU may need them re-made.

## Opt-in tests

None yet. A frame-timing test is planned for step 8.

# Bugs

<!-- template:start intro -->
Known faults that are not fixed yet. A small one can be fixed in a `/light-step` session; a
bigger one gets a `/next-step` session of its own ("Kind of session" there). An entry says what
was seen, where and when, whether it has been reproduced, and a first guess at the cause. A
fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose are not
bugs: they are under "Known limits" on the feature's page in
[features/](features/).
<!-- template:end intro -->

- **Crash in MetalFX's temporal scaler after a failed GPU frame** (owner, 2026-12-07, the evening
  of step 15; seen once, not reproduced). The window (`.build/release/Lepine`, settings domain
  `Lepine`: ray tracing with accumulation, 120 fps, Moving Light on, Resolution Scaling never set,
  so Dynamic) logged "a frame failed on the GPU", then aborted: `failed assertion 'ANE inference
  operation failed'` (MPSGraph, Code=-19, inferenceCount 129). The crash report
  (`~/Library/Logs/DiagnosticReports/Lepine-2026-12-07-220844.ips`) shows it on MetalFX's own
  queue, in `-[_MFXTemporalScalingEffectV4 encodeToCommandBuffer:]` running an MPSGraph on the
  Neural Engine: Apple's code, reached only through `TemporalScaler` (Performance → Resolution
  Scaling, step 14a). First guess: the failed GPU frame (the hang below) left the scaler's
  inputs or shared events bad, and its Neural Engine step asserts rather than reporting an
  error. Moving Light keeps the long averaging from settling, which may make Dynamic switch the
  scaler on more often at 120 fps; but Dynamic stays at full size at the default window size
  (about 100 fps here) and full screen (about 104 fps, [performance.md](features/performance.md)),
  both over its 90 fps line, so the scaler runs only at 50% or 33%, or when frames fall under
  90 fps (another app on the GPU, say).
  Tried (light session, 2026-12-07): the window at 50% scaling, Moving Light on, 120 fps, fill
  paths, for about 4 minutes in all: no failed frame, no crash; at Dynamic, full size, 1 minute:
  2 failed frames, no crash (the scaler wasn't in use). Not reproduced. Guard added: after a
  failed frame the next gets a new scaler and denoiser and no history
  (`FrameHistory.startAfreshIfAFrameFailed`; [resolution-scaling.md](features/resolution-scaling.md),
  "Decisions"); whether it stops the abort is unknown. Frames queued before the failure is
  reported still use the old scaler. Next: if it aborts again, note whether a "frame failed"
  line came first, and try a long run (an hour) at 50% to count. Advice given: Performance →
  Resolution Scaling → Off avoids the scaler.

- **GPU hangs while drawing ray-traced frames, now rarer** (found 2026-12-06, step 11b-1;
  narrowed 2026-12-07). Now and then a command buffer fails with "Caused GPU Hang Error"
  (`kIOGPUCommandBufferCallbackErrorHang`) and the frames in flight with it are discarded. Seen
  in the window (3 in about 8 minutes, full window, ray tracing with accumulation; once, after
  many, macOS stopped running the app's GPU work and the window stayed white until relaunched)
  and in stills.

  Most of it was a still's surface pass overlapping the last batch's tracing: fixed by waiting
  on the CPU (`RayTracedLighting.encode`; the measurements and what didn't work are in
  [ray-tracing.md](features/ray-tracing.md), "Decisions"), guarded by `RepeatedRenderTests`.
  Before the fix a run of 300 1024-sample stills of `LiveRayTracingTests`' floor under a roof
  gave about 3 wrong stills and 1 or 2 hangs; since, 0 wrong and one GPU failure in 22 runs (its
  message wasn't kept). What is left, untested: other apps' GPU work overlapping the tracing
  (the window server, Photos' `mediaanalysisd`, a second Lepine; a batch failed once while this
  app had nothing else on the GPU), or the display sleeping or dimming. In the window a frame
  builds its acceleration structure between the last frame's tracing and its surface pass, an
  order that never failed in stills; `RepeatedRenderTests.windowFramesDontFail` gave 0 failed
  frames in 2 × 5000 at 2560 × 1600. On 2026-12-07 (after step 13a's merge) full
  `scripts/test.sh` runs hung now and then in whichever GPU test was running
  (`RepeatedRenderTests`, `RubyRefractionTests`): 4 of 7 runs with step 13a, 2 of 5 on the
  commit before it, run alternately on the same Mac, so lamp shadows don't clearly add to it;
  `RepeatedRenderTests` alone gave 0 in 6 runs (5,994 stills). The owner's first launch after
  step 13a logged "a frame failed on the GPU" once, the window otherwise working properly
  (owner, 2026-12-07); advice given: if it repeats, try Lighting → Lamp Shadows off for a while, to
  tell lamp shadows from the old fault. Next: run that measurement and the stills one with another
  app tracing, and with the display asleep, and count; if they fail, try the CPU's wait before
  each window frame's surface pass (it costs the window its frame overlap). Step 13c's full run
  (no renderer change) failed once in another way: `LampShadowTests.aClosedGapIsAsDarkWithLampShadows`
  measured the matte floor under a closed roof at 83.0 with lamp shadows against 60.5 without;
  the suite alone then passed 3 runs in 3. Possibly the same overlap fault (a wrong, too light
  still), not reproduced. Again on 2026-12-07 (a light session; no ray-tracing change), in a full run right
  after one that hung in the same test: its gold floor measured 61.2 with lamp shadows against
  80.8 without, too dark this time; the suite alone then passed 5 runs in 5. Step 13b-2's full
  run (no ray-tracing change) had `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime`
  find 1 of 999 stills different; the suite alone then passed. Its first full run on `main`
  after the merge hung in `RayTracingTests.finishedFloorsMatchTheStudioFromAnAngle`; the next
  passed. Step 14a (2026-12-07, no change to stills): two full runs in a row each hung once in
  `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime`. The suite alone then failed 3 of
  4 runs on the step's branch and 4 of 4 on `main`, each with a hang or a different still, far
  more often than the 0 in 6 measured that morning. Lepine wasn't running. Something on this Mac
  that day made it much worse; what is not known. Step 14b-2 (2026-12-07, evening): the step's
  branch failed 3 of its first 7 full runs (hangs in `AmbientOcclusionTests`, `RayTracingTests`
  and `ShadowMapTests`, a too-dark still in `LampShadowTests`; with its new long tests switched
  off too), then passed 8 in a row while `main` passed 7 of 7 between them, then failed 1 of
  3 more (a hang in `RubyRefractionTests`): 4 of 18 on the branch, every one in a still, whose
  tracing the step changed only by code that does nothing there. 20,000 window frames with and
  without moving parts gave 0 failed. Not clearly the step's doing; watch whether full runs fail
  more often from now on, and if they do, compare with the commit before step 14b-2. Step 17b (2026-12-08): the first movie exported from File → Export Video… failed at its first
  ray-traced still ("Impacting Interactivity") at the moment a window frame failed too: a window
  frame still on the GPU when the still began tracing, the overlap above. Movies (and the sheet's
  trial frames) now wait for the queue to empty first (`FrameRenderer.waitUntilIdle`); the
  control channel's `still` doesn't yet, and might want the same wait. After step 17b's merge, two full runs
  on `main` in a row each had `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime` find
  1 of 999 stills different; the suite alone then failed 1 of 2 on `main` and 1 of 3 (a "Caused GPU
  Hang Error") on the commit before step 17b, which changed nothing the suite draws; the third full
  run on `main` passed. Workflow retro branch (2026-12-08, docs and `scripts/test.sh` only;
  conditions: AC Power, no other Lepine or test run): a full run failed in `LampShadowTests` (a
  hang) and `RepeatedRenderTests`; alone, `LampShadowTests` passed and `RepeatedRenderTests` failed
  (6 of 999 stills different, 3 failed frames: two hangs and the first **"Caused GPU Address Fault
  Error"** (`kIOGPUCommandBufferCallbackErrorPageFault`) seen: a read outside memory the GPU may
  use, which points at plan step A(2), the validation run, before blaming other GPU work). Three
  more full runs, same conditions: two hung in `LiveRayTracingTests.aTurningLightKeepsTheHistoryShort`,
  the third passed (328 tests), and that suite alone then passed: 1 clean full run in 4.
  After the merge, on `main`: the first full run overlapped another test run on the Mac (its
  conditions line showed `swiftpm-testing-helper×1`, whose project wasn't caught) and hung in
  `LampShadowTests`, `RayTracingTests` and `RepeatedRenderTests`; the next, with nothing else
  running, hung once in `RepeatedRenderTests`; the third passed: 1 clean in 3.

  **New lead (2026-12-08):** this Mac also ran another Metal project's tests and app (and ordinary
  desktop use) during many of these runs, unrecorded. Other GPU work overlapping the tracing fits the
  "bad days" with unchanged code. It can make the fault show more often but shouldn't cause it on its
  own: a correct renderer doesn't hang or draw wrong because the GPU is shared.

  **Plan (owner agreed in outline, 2026-12-08; a bug session of its own, two sub-steps):**
  - *A, diagnostics.* (1) Ask Metal for each failed command buffer's encoder status
    (`MTLCommandBufferDescriptor.errorOptions = .encoderExecutionStatus`) and log which pass was
    running (instance build, surface pass, tracing, accumulation, tone mapping). (2) An option on
    `scripts/test.sh` for Metal API and shader validation (`MTL_DEBUG_LAYER`, `MTL_SHADER_VALIDATION`),
    and one validated run of `RepeatedRenderTests`, to rule out an out-of-bounds read of our own.
    (3) A new soak script in `scripts/`: runs `RepeatedRenderTests` N times, counts failures, and saves the
    system's GPU log lines (`log show`) around each. (4) A lock in `scripts/test.sh` (`lockf` on a
    shared file) so two projects' GPU test runs on one Mac wait for each other; the other project
    gets the same line from its own session. Time the first soak run and report it.
  - *B, fix.* Measure quiet (nothing else on the GPU, Lepine closed) and busy (the other project's
    tests or Lepine's window running) separately; tell the owner before each measured run. (1) Stills:
    the CPU waits after every batch, not only at a new point; if busy soak runs then fail 0 in about
    10, keep it. (2) The window: the wait before each frame's surface pass; measure its frame-rate
    cost and show the owner before keeping it. (3) Safety net whatever the cause: a failed still or
    video frame is drawn again (up to twice); after a failed window frame, a new MetalFX scaler (merge
    branch `light-2026-12-07`); the control channel's `still` waits for the queue to empty
    (`FrameRenderer.waitUntilIdle`). (4) If (1) doesn't fix it, suspect the driver: keep the safety
    net and write a small reproduction for the owner to report to Apple.
  - *After the fix:* long tests stay out of the normal run. The soak script runs only on request;
    shortening `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime` to about 100 stills, with
    999 behind an environment switch (as `windowFramesDontFail` is), will be put to the owner then
    (removing or weakening a test needs their OK).

- **The control channel keeps working on a command it has answered "timed out"** (found
  2026-12-06, v1.1 code review, step 12c; read in the code, not reproduced). The reply's task
  isn't cancelled (`ControlChannel.swift`), so the next line on the connection runs beside it;
  a `screenshot` of a hidden (not minimized) window waits for a frame forever and writes its PNG
  long after the error, and a retry queues another. `record` finishes when the frame numbered
  `count − 1` arrives, but each frame's handler is its own main-actor task, so if the last lands
  first the earlier ones are dropped ("couldn't write every frame"); a window closed while
  recording never finishes it. First fix to try: finish on the number of frames received, hand
  pending captures `nil` when the window's renderer detaches, and drop captures the channel has
  given up on.

- **A window frame that fails part-way through encoding leaves its history out of step**
  (found 2026-12-06, v1.1 code review, step 12c; read in the code, not reproduced: it needs a
  Metal resource that can't be made). `FrameRenderer` flips the accumulation's `current` image
  and records the frame's history before the depth of field, tone mapping and capture are
  encoded; if one of those throws, the last command buffer isn't committed and the next frame
  reads a history that was never written as if it were the last frame's. First fix to try:
  record the history and flip `current` just before the commit, or start the history again
  when a frame throws.

- **No window at the first launch of a fresh build, once** (seen 2026-12-07, step 13c): `open
  build/Lepine.app --args --control` started the app (the control channel answered "no Lepine
  window open") but no window appeared for about 20 s; `open build/Lepine.app` again opened
  one. Not reproduced in two more launches, one right after rebuilding the bundle. First guess:
  the saved window frame's name had just changed (`docs/tweaks.md`), or window restoration.

- **The barrel jumps 72° at midnight** (found 2026-12-07, step 13c's review; measured with a
  throwaway test): `Calibre.pose` at 23:59:59.9999 and 00:00:00 differ by −1.257 rad (a fifth of
  a turn) for the barrel; every other arbor is within 0.01 rad. The time wraps each day
  (`WatchTime`) and the barrel doesn't make a whole number of turns a day. Once a day at real
  time, but every 24 s at Time → ×3600 Speed; the barrel is mostly under its bridge. First
  fix to try: give the barrel's angle a period of a whole day (or of 12 hours), since nothing
  models the mainspring running down yet.


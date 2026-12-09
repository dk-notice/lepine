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
  reported still use the old scaler. Merged with the GPU-hang bug session (2026-12-09).
  Next: if it aborts again, note whether a "frame failed"
  line came first, and try a long run (an hour) at 50% to count. Advice given: Performance →
  Resolution Scaling → Off avoids the scaler.

- **GPU hangs while drawing ray-traced frames: none since the Mac restarted** (found 2026-12-06,
  step 11b-1; bug session 2026-12-09). Now and then a command buffer failed with "Caused GPU Hang
  Error", "Impacting Interactivity" (macOS stopping work that held up the screen) or, once, "Caused
  GPU Address Fault Error" (a read outside memory the GPU may use), and its frame was lost. Seen in
  the window (3 in about 8 minutes once; once macOS stopped running the app's GPU work until it was
  relaunched), in an export's first still, and in test runs, in whichever GPU test was running:
  on 2026-12-07 and 08 about half of all full `scripts/test.sh` runs, and `RepeatedRenderTests`
  alone 4 of 4 one afternoon after 0 of 6 that morning, with unchanged code.

  Fixed earlier: a still's surface pass overlapping the last batch's tracing (the CPU waits:
  [ray-tracing.md](features/ray-tracing.md), "Decisions"; guarded by `RepeatedRenderTests`).

  What the bug session found (2026-12-09, the Mac restarted at 18:47 on 2026-12-08 after about 14
  days up; details and numbers in [gpu-failures.md](features/gpu-failures.md), "How it was
  checked"): **no failure at all** in 51 runs of the 1,000-still test and 52 full test runs (about 100,000
  stills in all), quiet or beside
  Lepine's window filling the GPU, on this branch or on `main` without its changes, nor in four
  24 s full-screen stills beside the window. Metal's validation found no error of ours. macOS's
  four GPU restart reports for Lepine (2026-12-06, `/Library/Logs/DiagnosticReports/gpuEvent-*`)
  all give "CDM Kill timeout": the system tried to stop Lepine's compute work and it didn't stop in
  time. Best guess: the GPU gets into a bad state after GPU restarts or long uptime (and other programs'
  GPU work, unrecorded then, may have set it off); a fault of ours that only that state shows can't
  be ruled out. Not proven either way: the fault couldn't be made to happen.

  In place now: each failure names its pass, a failed still or video frame is drawn again, a window
  starts its history afresh, and each test run's conditions line gives the uptime and GPU restarts
  since boot ([gpu-failures.md](features/gpu-failures.md)).

  Next, when it comes back: note the conditions line; run `scripts/soak.sh 10 all` and see which
  pass the failures name. If it fails only long after a restart, restarting is the remedy and this
  can close. If it fails soon after one: `scripts/test.sh --validate` in a soak, and the untried
  leads, each measured with soaks before and after: the CPU waiting after every batch, not only at
  a new point (`RayTracedLighting.encode`); keeping the instance descriptor buffer alive until the
  frame finishes (`SceneAccelerationStructures.encodeFrame` drops it when encoding ends, and Metal's
  documentation doesn't say whether a command buffer keeps it); shorter tracing dispatches for
  large stills (about 90 ms a batch at 4080 × 2422 against 6 ms for a window frame). If none
  helps, write a small reproduction for Apple.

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


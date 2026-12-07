# Bugs

<!-- template:start intro -->
Known faults that are not fixed yet. A small one can be fixed in a `/light-step` session; a
bigger one gets a `/next-step` session of its own ("Kind of session" there). An entry says what
was seen, where and when, whether it has been reproduced, and a first guess at the cause. A
fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose are not
bugs: they are under "Known limits" on the feature's page in
[features/](features/).
<!-- template:end intro -->

- **GPU hangs while drawing ray-traced frames** (found 2026-12-06, step 11b-1). Now and then a
  frame's command buffer fails with "Caused GPU Hang Error" (`kIOGPUCommandBufferCallbackErrorHang`)
  and the frames in flight with it are discarded. Seen in the window (3 in about 8 minutes, full
  window, ray tracing with accumulation, real time and stopped) and offscreen: 90 s of live
  ray-traced frames at 2560 × 1600 (a gilt floor under a matte roof) gave 0 to 14 failed buffers
  a run before step 12-3. Once, after many, macOS stopped running the app's GPU work: every
  frame failed and the window stayed white until relaunched. Step 12-3 tested the first guess,
  not-a-number rays: the tracer now refuses any ray that isn't finite, and the one source of
  not-a-number paths found (GGX sampling) is fixed, yet the same 90 s run, waiting for each
  frame, still gave 0 failed in 8,220 frames and 1 in 7,894. So the cause is something else.
  The window now counts and logs failed frames (`failed` in the control channel's `stats` and
  `frames`). Next guesses, untested: the watchdog stopping a long command buffer while another
  app uses the GPU, or the acceleration-structure rebuild each frame.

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

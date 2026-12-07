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

  The same fault likely makes a ray-traced render now and then come out slightly wrong with no
  error (2026-12-07). The same 1024-sample still of `LiveRayTracingTests`' floor under a roof
  (128 × 96), rendered 299 times in one test with nothing else running, differed from the first
  in 3 (about 1.28 levels on average, over 11,500 of its 12,288 pixels); waiting for each batch's
  command buffer before the next didn't cure it: of six such runs, two finished (0 and 1 in 299)
  and four stopped on an error, at least three of them a GPU hang.
  With Metal's shader and API validation on: 0 in 299, no message (validation slows the GPU,
  which may hide it). In full test runs the picture tests' values were the same to the last digit
  in 79 of 80 runs without outside load, and changed in 3 of 30 while `Lepine --render` filled
  the GPU, which also gave GPU hangs and "innocent victim" failures. This is what made
  `LiveRayTracingTests.shadowsComeCloseToTheManySampleStill` (MetalFX, 6.82 against 6),
  `RubyRefractionTests.accumulatedRubyComesCloseToTheManySampleStill` and
  `aClearPartTurnedAsTwoRingsRendersAsOne` fail once each in earlier full runs; their messages
  now print the measured value. Reproduce: a test rendering one still 300 times and counting
  the ones whose `bgraBytes` differ (about 10 s).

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

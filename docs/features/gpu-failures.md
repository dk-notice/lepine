# GPU failures

## What it does

Now and then the GPU fails a frame: macOS stops the work and reports "Caused GPU Hang Error",
"Impacting Interactivity" or a page fault (why: "Cause", below). Lepine then:

- **Says where it failed.** The error names the kind of failure and each pass Metal reports as
  faulted, affected, not started or unknown (by its encoder's label), e.g. `The GPU couldn't finish the frame: page fault (a read
  outside memory the GPU may use); faulted: Ray tracing; not started: Tone mapping`.
- **Draws a still or video frame again**, up to twice, after the GPU's queue has emptied: for
  `--render`, `--video`, File → Export Video… (its trial frames too) and the control channel's
  `still`. A failed window-lighting frame's history is marked failed at once, so the retry starts it
  afresh. Each retry is
  logged (`Lepine: a picture failed on the GPU (…); drawing it again (1 of 2)`); a third failure
  is reported as before.
- **Starts a window's history afresh** after a failed window frame: the next frame gets a new
  MetalFX scaler and denoiser and no history ([resolution-scaling.md](resolution-scaling.md)).
  A failed window frame isn't shown; the window logs the first of each run of failures, with its
  reason.

And for finding the cause, three tools: Metal's validation (`scripts/test.sh --validate`), a
soak script (`scripts/soak.sh`), and a lock that keeps two projects' GPU test runs apart.

## How to use it

```
scripts/test.sh --validate RepeatedRenderTests   # Metal API and shader validation; reports counted
scripts/soak.sh                                  # 10 runs of RepeatedRenderTests, failures counted
scripts/soak.sh 30 all                           # 30 full test runs
```

`soak.sh` first builds with one run it doesn't count, then writes
`build/soak/<date-time>/summary.txt`, and for each failed run `run-N.log` (its test log) and
`run-N-system.log` (macOS's GPU log lines from the run). Close Lepine first: it fills the GPU by default.

Every `scripts/test.sh` run (and so every soak run) starts with a conditions line:
`Conditions: AC Power; other GPU programs or test runs: none; up 6 h, GPU restarts since: 0`.
"Up" is the time since the Mac started; "GPU restarts" counts macOS's `gpuEvent` reports in
`/Library/Logs/DiagnosticReports` since then.

## Cause

Most likely the Mac, not Lepine (owner, 2026-12-09). From 2026-12-06 to 2026-12-08 failures
were common: about half of all full `scripts/test.sh` runs, and `RepeatedRenderTests` alone 4 of 4
one afternoon after 0 of 6 that morning, with unchanged code; in the window, 3 in about 8 minutes
once. The Mac had then been up about 14 days, through many GPU restarts during development, and
its graphics had slowed down generally, not only in Lepine. After a restart on 2026-12-08 no
failure happened at all in about 100,000 stills and 52 full test runs, on the new code or on
`main` without it ("How it was checked"), and Metal's validation found no error of ours.

macOS's GPU restart reports for Lepine from that time
(`/Library/Logs/DiagnosticReports/gpuEvent-*`) all give "CDM Kill timeout": the system tried to
stop Lepine's ray tracing and it didn't stop in time. Lepine's long tracing batches (about 90 ms
at 4080 × 2422 against 6 ms for a window frame) are likely the first work to hit that limit once
the GPU is slow.

Fixed earlier, a real fault of ours: a still's surface pass overlapping the last batch's tracing
(the CPU now waits: [ray-tracing.md](ray-tracing.md), "Decisions"; guarded by
`RepeatedRenderTests`).

**If failures come back,** look at the test run's conditions line (uptime and GPU restarts since
boot) and run `scripts/soak.sh 10 all` to see which pass the failures name.
- Long after a restart, or after GPU restarts: restart the Mac.
- Soon after a restart: treat it as a bug in Lepine. Run `scripts/test.sh --validate` in a soak,
  then try these, each measured with soaks before and after: shorter tracing dispatches for large
  stills; the CPU waiting after every batch (`RayTracedLighting.encode`); keeping the instance
  descriptor buffer alive until the frame finishes (`SceneAccelerationStructures.encodeFrame`
  drops it when encoding ends, and Metal's documentation doesn't say whether a command buffer keeps
  it). If none helps, write a small reproduction for Apple.

## How it works

- **Which pass.** Every command buffer the renderer makes comes from
  `MTLCommandQueue.makeReportingCommandBuffer()`, which sets
  `MTLCommandBufferDescriptor.errorOptions = .encoderExecutionStatus`. When one fails, Metal puts
  each encoder's state in the error (`MTLCommandBufferEncoderInfoErrorKey`), and `GPUFailure`
  writes it out by the encoders' labels (`GPUPass.label`, and a few of their own, such as
  "Still supersampling"; "unlabeled" for one without). Window frames carry it in
  `FrameTiming.failure`.
- **Drawn again.** `GPURetry.draw` catches `RendererError.gpuFailed` only, waits for the queue to
  empty (`FrameRenderer.waitUntilIdle`) and draws again. It wraps `RenderCommand.frame`, the one
  place a still and a video frame are drawn, and the window's `renderStill`. The renderer itself
  doesn't retry, so tests still see every failure.
- **The control channel's still** now waits for the window's frames still on the GPU before it
  traces, as a movie does: a still tracing beside a window frame once failed with it (step 17b).
- **The lock.** `scripts/test.sh` runs itself again under `lockf(1)` on `/tmp/gpu-test-run.lock`;
  a second run prints `Waiting for another GPU test run on this Mac to finish (/tmp/gpu-test-run.lock)…`
  and starts when the first ends; if `lockf` can't use the file, the run stops with a message. Another project gets the same protection by adding the same lines to its own test
  script.

## Files

`Sources/Renderer/GPUFailure.swift`, `Sources/LepineApp/GPURetry.swift`,
`Sources/Renderer/FrameHistory.swift` (`startAfreshIfAFrameFailed`), `scripts/test.sh`,
`scripts/soak.sh`.

## How it was checked

- `GPUFailureTests`: Metal's error codes are named, another error keeps its own words, and the
  renderer's command buffers ask for each encoder's state.
- `GPURetryTests`: a drawing that fails twice is drawn a third time with the queue emptied before
  each try; a third failure reaches the caller; another error isn't retried. (The GPU can't be
  made to fail on purpose, so a stand-in drawing throws Metal's failure.)
- `ScaledRayTracingTests`: after a failed frame, the next gets a new scaler.
- Two `scripts/test.sh GPUFailureTests` started together: the second waited for the first, then
  both passed (one-off, GPU-hang bug session, 2026-12-09).
- Measurements, 2026-12-09, M4 Max, 6 h after a restart, Lepine closed unless said:
  `RepeatedRenderTests` under `--validate`: 999 stills alike, no validation report (`RayTracingTests`
  under it: only "unused binding" notes). 40 runs of
  `RepeatedRenderTests.aRayTracedStillComesOutTheSameEveryTime` (39,960 stills): 0 failed. 10 full
  test runs: 0 failed. 10 runs of the still test beside Lepine's window filling the GPU: 0 failed,
  and 0 failed window frames. 6 full runs each of this branch and of `main` (without these
  changes), alternately, beside the window: 0 failed. 30 full test runs of the finished branch: 0
  failed. Four 4080 × 2422 stills at 4,096 samples
  (about 24 s each, about 90 ms a tracing batch) beside the window: 0 failed (one-off, GPU-hang
  bug session).

## Not checked

- That the retry and the fresh history help when the GPU does fail: no failure could be made to
  happen (above).
- What `GPUFailure` writes for a real hang: no hang happened after it was added.

## Known limits

- The cause isn't proven: the failures couldn't be made to happen after the restart ("Cause").
- A retry hides a failure from whoever made the still; only the log shows it. A retried trial
  frame of the export sheet counts its failed try in the time estimate, making it too long.
- A window frame isn't drawn again: it is dropped and the next one drawn.
- The lock works only between scripts that use it.

## Decisions

- Retry in the app (`RenderCommand.frame`, `renderStill`), not in `renderOffscreen`: the tests
  call the renderer directly and must keep seeing every failure (GPU-hang bug session, 2026-12-09).
- Two retries: a failure has never been seen twice in a row on one still; a third try costs
  little next to a failed movie.
- Every command buffer asks for its encoders' states: no measurable cost (the 1,000-still test took
  13.64 to 13.71 s in three runs each with and without it), and a hang without them can't be placed.

# Resolution scaling

## What it does

Traces a ray-traced window frame smaller than the window and has MetalFX's temporal scaler
enlarge it, so a slower GPU or a bigger screen can keep up with Performance → Frame Rate. Image quality
comes first: by default (Dynamic) the picture shrinks only when the frame rate falls well short,
not to win a few frames a second.

Four choices:

- **Off:** every pixel traced, as before step 14a.
- **Dynamic** (the default): full size unless frames fall under 75% of the chosen rate (at 120 fps,
  under 90) with the GPU busy. Then it traces only as small as needed, never below half the
  width and height, and grows back when the GPU has room.
- **50%:** always half the width and height (a quarter of the pixels).
- **33%:** always a third, the most MetalFX enlarges.

At 50% full screen the picture is close to full size, a little softer. At 33% the wheel teeth and
the hairspring show stair-stepped edges.

## How to use it

- **Performance → Resolution Scaling** picks a choice. It is greyed out without ray tracing or with
  Lighting → Denoiser on MetalFX or None, which always trace every pixel.
- View → Show Statistics shows the size traced: "Ray-traced, accumulation, 1 path at 70%".
- Over the control channel: `set scaling off|dynamic|50|33`, `get scaling`, and `scale 70%` in
  `stats` ([control-channel.md](control-channel.md)).
- `--render --ray-tracing window --scaling 50` (or `33`) renders a window run traced at that size
  ([app-and-render.md](app-and-render.md)).

## How it works

**The frame.** In a scaled frame (`FrameRenderer`'s `liveScale` under 1, ray tracing with the
accumulation) everything up to the accumulation runs at the smaller size: the surfaces, the
tracing and the accumulation. `FrameRenderer.tracedSize` rounds the size up, so MetalFX never
enlarges by more than 3×. The accumulation writes the background's light into uncovered pixels,
because MetalFX keeps no "nothing here" marker. `TemporalScaler` (MetalFX's
`MTLFXTemporalScaler`) then enlarges the light to the window's size, using the camera's jitter (in
traced pixels), the depth and the motion vectors. It does the temporal antialiasing's job, so that
pass doesn't run in scaled frames. With depth of field on, the traced depths are enlarged to the
window's size (`enlargeDepths`, nearest pixel) before the blur.

The scaler is not MetalFX's denoiser (`TemporalDenoiser`): it doesn't remove grain. It enlarges
the accumulation's already-clean light, so any grain left in shadows is enlarged into blotches.

`FrameHistory` keys the previous frame by the traced size, so a new size starts the accumulation
afresh, and holds one scaler. Making a scaler took 145 ms on an M4 Max, and over a second the
first time. So a window's history (`makesScalersInBackground`) makes a new one on another thread
and meanwhile traces at the size the last one takes, or at full size. Offscreen renders and tests
make it at once.

**Dynamic.** `ResolutionBudget` (App module) watches the frames drawn and each frame's GPU time
(`FrameTiming.gpuTime`) against the chosen rate, a second at a time:

- At full size it scales only when frames drawn are under 75% of the rate, the GPU is over 92%
  busy and Performance → Ray Tracing Paths is down to one path (paths go first). It jumps to the size
  the frame rate predicts (pixels in proportion to the frames that fit, aiming at 85%), among
  100, 90, 80, 70, 60 and 50%. Full size is then held off for 30 s.
- Scaled, it steps down a tenth while frames run long (over 92% busy, or two frames longer than
  the interval), and steps up a tenth while the GPU is under 80% busy. A size that ran long isn't
  tried again for 30 s.
- If even 50% doesn't hold the rate, it tries full size again once the 30 s are up: the
  enlarging is paid at the window's size, so scaling can buy less than its share of the pixels.
- A gap of over half a second between frames (display asleep, window hidden) starts the judging
  again rather than counting as slow frames.
- A new rate or window size, or a frame that isn't ray-traced, starts again at full size.

While Dynamic scales, Performance → Ray Tracing Paths stays at one path. 50% and 33% leave the paths to
Fill the GPU as usual, judged at the traced size.

## Files

- `Sources/Renderer/TemporalScaler.swift`: MetalFX's temporal scaler for one pair of sizes.
- `Sources/Renderer/FrameRenderer.swift`: the scaled path in `Lighting.live` frames, `tracedSize`.
- `Sources/Renderer/FrameHistory.swift`: the scaler, made in the background for a window
  (`ScalerMaking`).
- `Sources/Renderer/Accumulation.metal`, `TemporalAccumulation.swift`: the background written in
  (`fillsBackground`).
- `Sources/Renderer/DepthOfField.metal` (`enlargeDepths`), `DepthOfField.swift` (`enlarged`).
- `Sources/LepineApp/ResolutionScaling.swift`: the menu's choices and `ResolutionBudget`.
- `Sources/LepineApp/MovementView.swift`: `chooseTracing`, the size and paths for each frame.
- `Sources/LepineApp/LepineApp.swift` (the menu), `ViewSettings.swift`, `ControlCommand.swift`,
  `RemoteControl.swift`, `StatisticsOverlay.swift`, `RenderCommand.swift` (`--scaling`).
- `Tests/RendererTests/ScaledRayTracingTests.swift`, `LayoutCheckTests.swift`;
  `Tests/AppTests/ResolutionBudgetTests.swift`, `ControlCommandTests.swift`,
  `RenderCommandTests.swift`

## Known limits

- **MetalFX's enlarging is paid at the window's size.** The scaler's time isn't one of the named
  passes (MetalFX makes its own encoders), so the control channel's pass times leave it out. In
  the app at 50% full screen it took about 3.7 ms of the 7.4 ms frame (the frame less the named
  passes), far more than with blank inputs. On the M4 Max, 50% therefore saves less than three
  quarters of the work.
- **Grain is enlarged too.** Where the accumulation still has grain (shadows, reflections of
  moving parts), the scaler turns it into blotches the size of a traced pixel.
- Each size change restarts the accumulation, so a scaled shadow is grainy again for about half a
  second.
- When even 50% can't hold the rate, Dynamic shows full size at the low rate for a second or so
  every 30 s before scaling again.
- With the control channel's `samples` fixed above one, Dynamic never scales: it judges at one
  path only.
- **A crash in MetalFX after a failed GPU frame is guarded, not proven fixed.** Once (2026-12-07)
  the window aborted inside the scaler's Neural Engine step right after a frame failed on the
  GPU; see `docs/bugs.md`. Frames already queued when the failure is reported still use the old
  scaler. Making the new one takes about 145 ms, and the window traces at full size meanwhile;
  with MetalFX's denoiser, its remaking stalls one frame for 120 to 340 ms. The test sets the
  failure by hand (a command buffer can't be made to fail on purpose): that `renderFrame`
  records it and starts afresh was checked by reading the code.
- Not tried on the case it was built for, an M4 Pro with a 5K display: `ResolutionBudgetTests`
  models it from the times in [performance.md](performance.md), "On an M4 Pro".
- How a scaled picture looks in motion (ghosting behind the swinging balance) is judged by eye.
  Dynamic's size changes haven't been measured in the running app since the last fixes to it, nor
  scaled frames run under Metal API validation.

## Decisions

- **Four choices, Dynamic by default, and Dynamic only for a big shortfall** (owner,
  2026-12-07): "image quality is more important than a sustained 120 fps", not "just to get
  8 fps more". The line is 75% of the chosen rate. Rejected: scaling at any shortfall, as
  planned, which would have scaled the M4 Max's 104 fps at 120.
- **Dynamic never below 50%** (owner, 2026-12-07): at 33% edges stair-step. 33% stays a fixed
  choice.
- **MetalFX's temporal scaler, not its denoiser** (step 14a): it enlarges in 1 to 1.7 ms with
  blank inputs against the denoiser's 4 to 8, and the accumulation already removes the grain.
  It replaces the temporal antialiasing in scaled frames.
- **Sizes in steps of a tenth, each a scaler and images of its own** (step 14a): MetalFX's
  variable input size within one scaler would need every pass to draw into part of full-size
  images. Making a scaler stalls a frame, so the window makes it in the background. Foldscape's
  `PreviewSize` gave the idea of fixed steps judged from frame times; its code wasn't reused,
  because it remakes MetalFX's denoiser on the frame.
- **A new scaler after a failed frame** (light session, 2026-12-07): when any of a window
  frame's command buffers fails, the next live frame drops MetalFX's scaler and denoiser and
  its history (`FrameHistory.startAfreshIfAFrameFailed`). Why: the one abort in MetalFX's scaler
  came right after a failed frame, inside Apple's code, where Lepine can't catch it.
- **Paths go before pixels** (step 14a, as planned): Dynamic judges only at one path and holds
  the paths at one while it scales.

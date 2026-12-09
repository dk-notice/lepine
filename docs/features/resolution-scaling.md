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

## How it was checked

- `ScaledRayTracingTests`:
  - A shadowed floor with a gilt block, 32 frames at a half and at a third, comes about as close
    to the 1024-sample still as at full size (measured: full 6.0 levels, a half 6.8, a third 7.2).
    With depth of field at f/4: full 3.3, a half 5.0.
  - The background keeps its exact color through the scaler.
  - A new scale starts the history again.
  - `tracedSize` never asks MetalFX for more than 3×.
  - A window makes its scalers in the background, keeping the last one meanwhile.
  - After a frame fails on the GPU, the next gets a new scaler and starts its history again
    (`aFailedFrameGetsAFreshScaler`).
- `ResolutionBudgetTests`, with made-up GPU times and frames drawn only as fast as that GPU
  finishes them:
  - stays at full size at 88% of 120 fps (the M4 Max case below);
  - at half the rate (the M4 Pro at 5K) scales and settles at 60%, where 60 fps holds;
  - never goes below half;
  - doesn't scale while paths can still go, or when the GPU isn't the cause;
  - climbs back to full size when the GPU has room;
  - doesn't swing between sizes;
  - ignores a pause in drawing;
  - goes back to full size when half doesn't hold either;
  - starts again for a new rate or size.
- `LayoutCheckTests` (the accumulation's new fields), `ControlCommandTests`, `RenderCommandTests`.
- MetalFX's temporal scaler timed with blank inputs on the M4 Max at 4112 × 2580: 1.67 ms from
  83% of the size, 1.32 from 67%, 1.03 from 50%. At 6144 × 3456 the times were erratic (median
  2.1 to 4.4 ms, slowest tenth up to 28 ms). Making one with synchronous initialization: 1.1 s the
  first time, then 145 ms; 1.7 s at 6144 × 3456 (one-off, step 14a).
- In the built app, full screen (4112 × 2580) at 120 fps on the M4 Max, over the control channel
  (one-off, step 14a):
  - Off and Dynamic gave the same frames, about 104 fps with 142 to 156 missed refreshes in 10 s:
    Dynamic stayed at full size.
  - With depth of field at f/4: 90.5 fps, just over the line; Dynamic stayed at full size.
  - With another program loading the GPU, Dynamic went to 60% then 50%.
  - Fixed 50%: 120 fps at 7.0 ms a frame (depth of field off), the named passes adding to 3.6 ms.
  - Screenshots at Off, 50% and 33% were compared by eye: 50% a little softer, 33% with
    stair-stepped teeth.
  - Performance → Resolution Scaling listed Off, Dynamic, 50% and 33%. Choosing 50% by desktop control
    set it (`get scaling` read `50`), and the overlay read "1 path at 50%".

## Not checked

- The owner's M4 Pro with a 5K display, the case this was built for: `ResolutionBudgetTests`
  models it from the times in [performance.md](performance.md), "On an M4 Pro".
- How a scaled picture looks in motion (ghosting behind the swinging balance): judged by eye only.
- Dynamic's size changes in the running app after the review's fixes. A second copy of Lepine,
  started without the control channel, was running when this was to be measured.
- Metal API validation with scaled frames.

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

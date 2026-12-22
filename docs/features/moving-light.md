# Moving light

## What it does

Lighting → Moving Light turns the whole photographed studio slowly round the movement, once a
minute, clockwise seen from the dial. Its lamps' highlights travel across the polished parts:
the bright streak of the circular graining on the winding wheels turns with it, the Côtes de
Genève stripes on the bridges brighten and fade, and the blued screws catch the light in turn.
The lamps' shadows and the parts' reflections of each other go round with it, with ray tracing
on or off. It is off by default. Off, the studio stands where it always has, and the picture is
the same as before step 15.

![The back, the studio at its usual place](../images/moving-light-back-0.png)
![The back, the studio turned 90°](../images/moving-light-back-90.png)

## How to use it

**Lighting → Moving Light** switches it on or off. It is kept between launches. Each time it is
switched on, the studio starts from its usual place. It runs on the Mac's clock, not the watch's,
so Time → Paused and the other speeds leave it turning. The control channel's `set moving-light
on|off` does the same ([Control channel](control-channel.md)), and its `still` renders the studio
at the turn of the last frame drawn.

A still at a chosen turn:

```
swift run Lepine --render frame.png --light-turn 90    # degrees, clockwise seen from the dial
```

`--light-turn` takes a plain number of degrees, negative or with a fraction (`-30`, `12.5`), up
to 3600 either way; 0 by default.

## How it works

- **One turn for every lighting.** The studio has always been turned 1.0 rad about +Y
  (`FrameRenderer.environmentTurn`, [Materials and lighting](materials-and-lighting.md)). The
  moving light turns it further about +Z, the movement's axis, by `RenderScene.lightTurn`
  (radians). Every lighting reads the studio through `inStudio` (world to studio: the +Z turn
  undone, then the +Y one) and `fromStudio` (back) in `MeshShading.h`. That covers the studio
  light (`StudioLight.h`), ambient occlusion, the ray tracer and its aimed lamp rays
  (`RayTracing.metal`). The shadow maps' lights are placed by `StudioTurn` in Swift, the same
  turn. The turn reaches the shaders as `lightTurn` in `FrameUniforms` and `TraceUniforms`.
  Nothing else changes: the blurred studio, its diffuse terms and its lamps are prepared once,
  in the studio's own frame.
- **At 0 nothing changes.** The +Z turn by 0 leaves a direction exactly as it was, so the stored
  reference images still match.
- **The clock** (`MovingLight`, LepineApp): from the moment it is switched on, a whole turn
  every `MovingLight.secondsPerTurn` (60 s), worked out from the time each frame is posed for. It
  is never added up frame by frame, and it is kept within one turn, so a long run loses no
  precision.
- **The accumulation.** A turning studio moves every shadow and reflection, so a frame whose
  turn differs from the last one's keeps every pixel's history to 32 frames, as a camera move
  does (`sceneChanged`, [Ray tracing](ray-tracing.md), "Long averaging"). The studio-only light
  each frame adds back is exact for the new turn, so highlights on open faces move crisply. Only
  the shadows and reflections of other parts are averaged over those frames. At 6° a second
  and 120 frames a second, 32 frames is about 1.6° of turn.

## Files

- `Sources/Renderer/MeshShading.h` (`inStudio`, `fromStudio`, `FrameUniforms.lightTurn`),
  `StudioTurn.swift`, `RenderScene.swift`, `ShadowMaps.swift`, `FrameHistory.swift`,
  `FrameRenderer.swift`, `RayTracing.metal`, `RayTracedLighting.swift`, `StudioLight.h`
- `Sources/LepineApp/MovingLight.swift`, `LepineApp.swift` (the menu item), `MovementView.swift`,
  `MovementScene.swift`, `ViewSettings.swift`, `ControlCommand.swift`, `RemoteControl.swift`,
  `RenderCommand.swift` (`--light-turn`)
- `Tests/RendererTests/StudioTurnTests.swift`, `LiveRayTracingTests.swift`,
  `LayoutCheckTests.swift`; `Tests/AppTests/MovingLightTests.swift`, `RenderCommandTests.swift`

## Known limits

- While it turns, still parts don't sharpen past 32 frames
  ([Ray tracing](ray-tracing.md), "Long averaging"). Their ray-traced shadows look as grainy as
  during a camera drag.
- The studio turns as a whole. There is no single lamp or sunbeam with a hard shadow of its own.
- The turn is about the movement's axis only. The studio's ceiling and floor stay in the same
  place relative to the movement's plane, whichever side it is seen from.
- How smooth the motion looks and how much grain it shows are judged by eye. The window's
  antialiasing (and MetalFX's denoiser) carries last frame's colors under a light turned about
  0.05° less: not looked at for a trail.
- Ray-traced shadows and reflections lag about 1.6° behind the exact studio light while it turns:
  worked out, not measured.

## Decisions

- **The whole studio turns, not a new lamp** (owner, 2026-12-07). Every lighting already reads
  the studio through one turn, so shadows and highlights move together and the step costs no GPU
  time. A sunbeam would need a new light in both lightings: parked in `docs/ideas.md`.
- **About the movement's axis, like a turntable** (owner, 2026-12-07). A turn about the vertical
  would put the lamps behind the watch for half of each turn, leaving the side in view dark.
- **Off by default** (owner, 2026-12-07): a moving light keeps the ray tracing's long averaging
  from settling.
- **On the wall clock, once a minute, starting from the usual place when switched on** (step 15):
  the light keeps moving while the watch is paused. 60 s a turn was picked so a highlight drifts
  rather than spins.

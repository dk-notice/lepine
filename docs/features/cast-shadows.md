# Cast shadows without ray tracing

## What it does

With ray tracing off, the studio's large softbox and its two small bright lamps cast shadows: each
part shades what lies beyond it, away from the light, with edges as soft as the light is wide. A
shadow takes away 40% of the blocked light, not all of it (Decisions). Before this, the picture
without ray tracing had only [ambient occlusion](ambient-occlusion.md), which darkens gaps evenly
and points nowhere.

![The dial side up close, ray tracing off, with cast shadows](../images/cast-shadows-dial.png)

(Control channel: `set ray-tracing off`, `camera yaw 3.1416 pitch 0.05 distance 30`,
`still 16 <path>`, scaled to 720 pixels wide.)

The same view with Lighting → Lamp Shadows off (ambient occlusion alone):

![The same view without cast shadows](../images/cast-shadows-dial-off.png)

On polished metal a shadow shows only where the metal would have reflected the light, as in
the ray-traced picture: a hand over a gilt wheel leaves no dark band on it unless the wheel was
mirroring the softbox there.

## How to use it

**Lighting → Lamp Shadows** (on by default) switches the lamps' shadows in both pictures: with ray
tracing, the aimed shadow rays of [Ray tracing](ray-tracing.md); with Lighting → Ray Tracing → Off,
these shadow maps. It is kept between launches. It works with Lighting → Ambient Occlusion on or off.

```
swift run Lepine --render frame.png --ray-tracing off                     # with cast shadows
swift run Lepine --render frame.png --ray-tracing off --lamp-shadows off  # ambient occlusion alone
```

Over the control channel: `set lamp-shadows on|off`. Its pass times show the maps as
`shadow-maps` ([Control channel](control-channel.md)).

## How it works

**The lights** (`ShadowLights`): every pixel of the studio image brighter than 10 times its mean
luminance is bright; the three most powerful connected patches of such pixels are the lights,
and a bright pixel outside them joins the nearest one within half again that patch's own reach.
In "Studio Small 09" they are the softbox (about 26° × 22° across, 25° above the horizon) and
the two lamps (about 5° × 2.5°, 13° up, 118° apart round the horizon). Each light takes its
pixels' whole light, so the rest of the studio plus the three lights is the studio. For each,
the code keeps its center, its long and short axes across the sky and its spread along each
(twice the standard deviation: the half-width of a uniform ellipse with that spread), its share
of the diffuse light (nine spherical-harmonic terms, as for the whole studio), and its image
blurred for every roughness exactly as the whole studio is (`StudioEnvironment.prefilter`).

**The maps** (`ShadowMaps`, `ShadowMaps.metal`): each frame, the scene is drawn once more into a
2048 × 2048 depth image per light, one layer of a texture array each, in a single pass with an
instance per light. Each map looks along its light, its axes along the light's long and short
axes, and spans a sphere round every part (its radius rounded up to a whole millimeter, its
center moved to the nearest texel, so the maps don't creep as parts turn and the edges don't
shimmer). For the movement a texel is about 0.02 mm. Clear parts (rubies) are left out, as the
ray tracing's shadow rays skip them.

**The shading** (`StudioLight.h`, `CastShadows.h`): the studio-lit pass takes each light's share
of the diffuse light and of the reflection away from the whole studio's, and adds it back as far
as its map lets it reach. Where nothing is in the way the sum is the light without
shadows (within a level: each subtraction is kept from going below zero). Where something is,
the shadow strength (`LightingEffects.shadowStrength`, 0.4, passed to the shader in
`ShadowUniforms`) gives part of it back: a share that gets past, `lit`, becomes
`mix(1, lit, strength)` (strength clamped to 0…1), for the diffuse light and the reflection
alike. How far it reaches is worked out by percentage-closer soft shadows (Fernando, NVIDIA,
2005):

1. *Blockers:* 16 samples, each gathering four texels, look round the point for anything nearer
   the light, as far as a blocker 3 mm away could shade it (at most 32 texels). Their mean depth
   gives how far they are from the point.
2. *Diffuse light:* the light's ellipse at that distance is the shadow edge's width; 16 filtered
   comparisons over it (spread at most 64 texels) give the share of the light that gets past.
3. *Reflection:* a polished surface shows only the part of the light near its reflected
   direction. That direction is kept within the light's ellipse (Karis's "representative point",
   Unreal Engine 4, 2013) and the same blockers' distance carries it across the map; 16 more
   comparisons over the surface's own lobe there give the reflection's share.

Each sample is compared with the surface's own plane at that place, not the point's depth
(receiver-plane depth bias, Isidoro, GDC 2006), so a surface tilted towards a light doesn't
shadow itself across a wide filter; the point is also pushed off the surface by a texel and a
half, more where the light grazes it. A surface facing away from a light keeps its light: there
the light's share is the spherical harmonics' ringing, not light. The samples lie on a Vogel
spiral turned per pixel by interleaved gradient noise (Jimenez, 2014) and per frame, which the
window's temporal antialiasing and a still's 16 supersampling points average out; without
antialiasing the turn stays put so the edges don't shimmer.

With ambient occlusion on, it darkens only the rest of the studio's light: the lights' shares
have their own shadows.

## Files

- `Sources/Renderer/ShadowLights.swift` (the lights), `ShadowMaps.swift` (maps, pipelines,
  uniforms), `ShadowMaps.metal` (the maps' vertex function and layout kernel), `CastShadows.h`
  (the lookup), `StudioLight.h` (the shares taken away and given back); changes in
  `Shaders.metal`, `AmbientOcclusion.metal`, `FrameRenderer.swift` (the history also restarts
  when Lamp Shadows changes), `FrameHistory.swift`, `ScreenSpaceOcclusion.swift` (its fragments
  specialized too), `StudioEnvironment.swift`
  (`prefilter`, `irradianceTerms(of:)`), `GPUMesh.swift` (bounding sphere), `GPUPass.swift`
  (`shadowMaps`), `Lighting.swift` (`LightingEffects`, which was `RayTracedEffects`)
- `Sources/LepineApp/LepineApp.swift` (Lighting → Lamp Shadows no longer greyed out),
  `RenderCommand.swift` (`--lamp-shadows` with `--ray-tracing off`)
- `scripts/gpu-tests.txt` (`ShadowMapTests`), `scripts/measure-performance.py` (Lamp Shadows on)
- `Tests/RendererTests/ShadowLightTests.swift`, `ShadowMapTests.swift`; the re-approved
  `Tests/AppTests/References/back-ring-studio.png` and `back-ring-occlusion.png`; changes in
  `LayoutCheckTests.swift`, `PassTimerTests.swift`, `Tests/AppTests/RenderCommandTests.swift`
- `Tests/AppTests/ReferenceImageTests.swift`

## Known limits

- No reflections of other parts, and the rest of the studio isn't shadowed in reflections by
  the maps: a polished part's reflection is darkened where it points into a nearby part by the
  ambient occlusion instead ([Ambient occlusion](ambient-occlusion.md)), dark where ray tracing
  shows that part mirrored, often brighter.
- The first frame with cast shadows prefilters the three lights on the GPU and waits for it: a
  pause, once per run (with splitting the lights off on the CPU), on the first frame without ray
  tracing with Lamp Shadows on.
- Each light is an ellipse; the softbox's real shape (panels) isn't kept.
- A blocker further than 3 mm away along the light may be missed between samples; such a
  shadow from the softbox would be very soft anyway.
- The maps take about 48 MB of GPU memory, the lights' blurred images about 16 MB more.
- With ambient occlusion on, gaps are lighter than before: the lights' light reaching into them
  is no longer darkened by it, only by their shadows.
- Rubies, drawn opaque without ray tracing, cast no shadow (Decisions).
- A shadow over a bright reflection of the softbox on polished metal hardly shows: the
  reflection is so far past white that 60% of it still is (a mirror floor: 253.7 → 252.8 levels,
  against 7.5 ray-traced).
- The shadows are fainter than physically right: matte surfaces that the softbox lights get back
  60% of its blocked light (Decisions).
- The maps are redrawn every frame, but the edges' noise is averaged over frames: how a fast part's
  shadow (the balance) looks isn't checked.
- The split into three lights was measured on "Studio Small 09" only. A studio without three bright
  patches stops the first frame with a message.
- The darkest smudges on the back come from ambient occlusion, not the shadow maps: they stay with
  Lamp Shadows off and go with Ambient Occlusion off.

## Decisions

- **Shadow maps, not hardware shadow rays** (owner, 2026-12-07): the picture without ray tracing
  is the low-power one (a few watts against 42 W ray-traced); Lighting → Ray Tracing → Shadows is
  the full tracer without reflections, so it saves no power. Rays aimed at the lights would have
  matched the ray tracing exactly, at a cost not measured.
- **The softbox as well as the lamps** (owner, 2026-12-07): the lamps hold under a tenth of the
  studio's light; the softbox gives over half the light of a surface facing it, and its broad
  shadows are much of why the ray-traced picture looks real.
- **One switch, Lighting → Lamp Shadows, for both pictures** (owner approved, 2026-12-07).
- **Lights take their pixels' whole light, over 10 times the mean** (step 13b-1): taking only the
  light above it, as the ray tracing's lamps do (to keep the rest smooth for random rays), left a
  shadowed mirror nearly white; shadow maps have no noise to fear from a sharp edge.
- **Reflections shadowed towards the part of the light they show, diffuse light towards the whole
  light; receiver-plane bias** (step 13b-1): judging a reflection by whether the light's center is
  blocked put a dark band across a gilt wheel under the hour hand, and without the bias a post's
  top shadowed itself.
- **2048-texel maps, blockers up to 3 mm, 16 samples each for search, diffuse and reflection,
  filters at most 64 texels wide**
  (step 13b-1): a 48-texel search with 16 single-texel samples missed a thin post most of the
  time. About 1.2 ms a full-screen frame on an M4 Max.
- **Clear parts cast no shadow** (step 13b-1), as with the ray tracing's shadow rays, though the
  picture without ray tracing draws them opaque: the two pictures agree on what blocks light.
- **Shadow strength 0.4** (owner, 2026-12-07, after seeing the dial side at 100%, 60%, 40% and
  25%, and the back at 40% and 25% from six angles): at full depth the shadows are physically
  right (the softbox gives over half a dial-facing surface's light), but looked too dark ("Could
  we make the shadows much more subtle?"), and the ray-traced picture's matte shadows are fainter
  too. It applies to the diffuse light and the reflection alike: applied to the diffuse light
  alone, the back looked as at full depth. Not a menu setting; the tests check the shapes at
  full depth through `LightingEffects.shadowStrength`.
- **The ray-traced picture as the reference only where it is exact** (owner asked to check
  against it, 2026-12-07): lamp shadows' place and polished reflections, not matte shadows' depth.

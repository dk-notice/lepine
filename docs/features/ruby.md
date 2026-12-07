# Ruby jewels

## What it does

Ray-traced, the jewels, the pallet stones and the impulse pin are clear ruby. Light bends into
them, is absorbed on its way through, reflects inside them and comes out again, so you see into a
jewel: the steel pivot in its hole, the oil sink's steps, the metal it is set in, all tinted. Ruby
also **fluoresces**: its chromium absorbs green and blue light and gives much of it back as red,
which makes the jewels glow. The color is a raspberry pink, matched to photographs of Panerai
movements.

![Bridge jewels and the balance's cap jewel, ray-traced](../images/ruby-jewels.png)

Without ray tracing (Lighting → Ray Tracing off, `--ray-tracing off`) the rubies stay as before
step 7c-3: opaque, glossy and deep red.

## How to use it

Nothing to switch: it is part of the ray tracing, in the window and in `--render`
([Ray tracing](ray-tracing.md)).

```
swift run Lepine --render back.png --view back --size 3200x2000   # zoom in on the jewels
```

## How it works

- **A clear material** (`Material.absorption`, linear RGB per millimeter, natural log). A
  nonzero absorption makes a material clear to the ray tracing, with no diffuse light of its
  own. `Material.clear(absorption:fluorescence:)` makes one. `MovementScene` gives every `.ruby`
  part `Material.rubyAbsorption` and `Material.rubyFluorescence`. The refractive index comes
  from the reflectance at normal incidence the material already has
  (`Material.rubyReflectance`, n = 1.76): n = (1 + √f0) / (1 − √f0).
- **A path meeting ruby** (`tracePath` in `RayTracing.metal`). First the reflection ray, as on
  any part. If it leaves the movement, the studio's reflection is counted whole (noise-free) and
  the path then goes in. If it meets a part, half the paths follow the reflection and half go
  in, each counted twice. Going in, the path is bent by Snell's law about the same microfacet
  normal the reflection used, weighted by what the reflection's split-sum weight leaves
  (1 − reflected).
- **Inside** (`throughClearPart`). Rays inside don't cull faces, since the faces ahead are the
  part's back faces. At each face met, Fresnel's equations decide at random whether the path
  reflects back in (always beyond the critical angle, 34.6° in ruby: total internal reflection)
  or leaves, bent again. Along the way e^(−absorption · distance) of the light survives. After 6
  reflections inside, the path counts as dark. A face of another part met first (an opaque
  part: a jewel's wall is also its setting's; or another part's face seen from outside) ends the
  passage there, unbent, and the path meets that part next.
- **One surface, nothing inside:** the passage takes every face of a clear part it meets for
  the ruby's edge, so a clear part must have no faces inside it. The jewels are turned
  (`FramePart.Turning`, drawn by `TurnedShape`): their stepped cross-section spun round the
  arbor's axis, one closed surface. Stacked slabs, as the plates and bridges are drawn, would
  leave a face where two slabs meet; `Calibre.init` refuses a ruby frame part stacked from
  more than one slab (step 12-2).
- **Beyond:** the ray leaving the ruby goes on as a reflection would. It reads the studio if it
  leaves the movement, or lights the part it meets, taken as at least as rough as the ruby (the
  path regularization reflections use). A path through a clear part may take one more
  reflection ray than others, so a pivot seen through a cap jewel still reflects the studio.
- **Fluorescence** (`fluorescentGlow`). Traced from the eye, the light that ruby absorbs can't
  be followed, so the glow is estimated. Take the studio's light on the face the path entered by.
  Take the share of its green and blue that this path's passage absorbed. Multiply by
  `Material.fluorescence` and add the result as red, like diffuse light.
- **No shadows from rubies:** shadow rays skip clear parts by instance mask
  (`SceneAccelerationStructures.opaqueMask`/`clearMask`, `opaqueParts` in the shader). Treated as
  solid, a jewel put everything seen through it in its own shadow and came out grey.
- **What counts as clear:** `Material.isClear` (absorption not zero) in Swift, `isClear` in
  `MeshShading.h` (any absorption above zero) in the shaders; the same rule, since absorption is
  never negative (`Material.problems`). The instance mask, the G-buffer's marker and the tracer
  follow it; one test in `throughClearPart` is written out rather than calling `isClear`, so the
  pictures stayed the same (step 12-1).
- **In the G-buffer:** the visible surface's absorption goes in the diffuse color's place, and
  its alpha is −1 − fluorescence: negative marks a clear part, since a film thickness never is.
  All eight color targets are in use.
- **In the window:** a ruby's studio-only light is its reflection alone, so its refracted light
  and glow are averaged over frames with the rest of the difference
  ([Ray tracing](ray-tracing.md), temporal accumulation).

## Files

- `Sources/Renderer/RayTracing.metal` (`throughClearPart`, `fluorescentGlow`,
  `fresnelDielectric`, `refractiveIndex`, `tracePath`), `Material.swift` (`absorption`,
  `fluorescence`, `clear`, `rubyAbsorption`, `rubyFluorescence`), `MeshShading.h` and
  `FrameRenderer.swift` (`DrawUniforms`), `SceneAccelerationStructures.swift` (`InstanceData`,
  instance masks)
- `Sources/LepineApp/MovementScene.swift` (the ruby material)
- `Sources/Movement/FramePart.swift` (`Turning`), `Jewels.swift` (the jewels' rings),
  `Sources/Geometry/TurnedShape.swift` (the lathe); `Tests/GeometryTests/TurnedShapeTests.swift`
- `Tests/RendererTests/RubyRefractionTests.swift`, listed in `scripts/gpu-tests.txt`;
  `Tests/AppTests/ReferenceImageTests.swift`

## How it was checked

- `RubyRefractionTests` (a ruby slab 0.3 mm above a floor, seen straight down from 2 mm, 64
  samples):
  - `aClearSlabShowsTheFloorBeneathIt`: over a floor half white, half black, the slab without its
    glow shows the two halves more than 3 times apart in red; made opaque, within 1.2 times.
  - `thickerRubyIsDarkerAndRedder`: a 1.2 mm slab against a 0.2 mm one: green under 0.8 times,
    red over green more than 1.5 times.
  - `fluorescenceAddsRedOnly`: the glow raises red over 1.2 times, and red over blue too.
  - `aPrismReflectsLightInsideIt`: a 45° prism of pale ruby seen straight down shows the studio
    beside it through its top by total internal reflection (brightness 0.14; with internal
    reflections lost, 0.06); no pixel black.
  - `aClearPartTurnedAsTwoRingsRendersAsOne`: a ruby disc turned as two rings one on the other
    renders as the same disc turned as one ring (0 levels apart; 6.5 with the jewels' old
    stacked slabs, one face inside the ruby).
  - `accumulatedRubyComesCloseToTheManySampleStill`: 32 window frames of the slab within 6 levels
    of a 1024-sample still (measured 1.3 with antialiasing, step 7d-1; 3.6 before).
- `ReferenceImageTests`: `back-ring` re-made with clear rubies (owner approved, 2026-12-06, step
  7c-3). The other cases changed within the tolerance.
- `TurnedShapeTests`: every jewel's mesh is closed, holds its rings' volume, and its surface is
  only what shows (no face inside).
- `ReferenceImageTests`: `back-ring` re-made with turned jewels, clearer and deeper red where
  the slabs' inner faces had made the top of each jewel milky (owner approved, 2026-12-06, step
  12-2); the other cases within the tolerance.
- Stills of the back at 3200 × 2000, before and after turning the jewels: the milky top layer
  gone, the steel pinion's leaves now seen through a bridge jewel; the same with segments four
  times as fine, so the spokes are the pinion, not the lathe's facets; `--ray-tracing window`
  the same (one-off, step 12-2).
- Faults planted one at a time: every passage lost, the shadow mask removed (both caught by the
  slab and thickness tests), no absorption (thickness and glow tests), no glow (glow test),
  internal reflections lost (prism test; the first version of the test, a slab seen at 60°,
  missed it, because a flat slab never reflects totally inside) (one-off, step 7c-3).
- Stills of the back at 3200 × 2000 compared with Panerai photographs, and the absorption and
  glow chosen by eye with the owner from tiled renders (one-off, step 7c-3).
- The pallet stones in a window frame ending on a beat looked the same as in the still. With
  MetalFX the jewels kept their color but lost the detail seen through them (one-off, step 7c-3).
- GPU time per window frame at 2560 × 1600, best of five: 2.87 ms with clear rubies, 2.49 ms with
  them opaque (one-off, step 7c-3).

## Not checked

- How the moving pallet stones and impulse pin look in the running window: whether their
  refracted light lags behind them. Judged by eye on the running app.
- Against a measured jewel: the color is matched to photographs by eye.

## Known limits

- The color is chosen by eye, not measured: absorption (0.5, 9.8, 0.6) per mm against
  (0.08, 0.70, 0.38) fitted to Yuan, Guo and Liu's flame-fusion ruby.
- The glow is an estimate: lit by the unshadowed studio on the entry face, so a jewel in
  shadow glows as much as an open one; given back as pure red, spread evenly.
- Rubies cast no shadow, and light reaching parts through them isn't tinted or bent (no
  caustics).
- Where two clear parts touched, the passage would end at the shared face and the path enter
  the other as if from air. No two rubies touch in the 6497.
- No dispersion (colors separating), and the faces inside are smooth (no rough refraction).
- MetalFX gets the absorption as the jewels' diffuse albedo and blurs what is seen through them.
- About 0.4 ms more per window frame, though rubies cover few pixels.
- The studio-lit picture (ray tracing off) keeps opaque rubies.

## Decisions

- **Clear, with fluorescence, matched to Panerai jewels** (owner, 2026-12-06). Absorption from
  the measured ruby alone gave grey-pink jewels: they are only 0.2 to 0.45 mm thick. A deeper
  absorption alone gave dark mauve. The red glow of real jewels is largely fluorescence.
- **Absorption keeps ruby's order:** green absorbed most (the 550 nm band), red least, blue
  between (the 465–480 nm window), with more blue let through than measured, for the pink
  (step 7c-3).
- **A reflection of the open studio counts whole, then the path goes in;** only a reflection
  that meets a part competes with refraction. Lamp highlights on the jewels stay noise-free
  (step 7c-3).
- **Jewels turned, not stacked** (step 12-2): one closed surface by construction. Meshing
  every frame part as one surface would mean tracing each step's exposed ring separately,
  whose edges don't meet the walls' exactly: hairline cracks a ray slips through. Opaque parts
  keep their slabs. The oil sink keeps its two steps (owner, 2026-12-06); a true cone is in
  `docs/ideas.md`.
- **Shadow rays skip clear parts** rather than being traced through them. Solid rubies darkened
  what is seen through them. Bending shadow rays through them can't be done with any-hit rays
  (step 7c-3).
- **Ray tracing only:** the studio-lit picture keeps opaque rubies, since refraction needs rays
  (owner, 2026-12-06, in the step's proposal).

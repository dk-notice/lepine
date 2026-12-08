# Materials and lighting

## What it does

Every part is drawn in a physically based material: gilt wheels, rhodium-plated (silver) plates
and bridges, polished steel pinions and arbors, ruby jewels and pallet stones, a glossy
white enamel dial with black printing, and blued steel screws, hands and hairspring
([Blued steel](blued-steel.md)). The light comes from a
photographed studio all round the movement, so smooth parts show crisp reflections of its
softboxes and white backdrop, and rougher parts show softer, blurred ones. The reflections move
across the parts as the watch is turned. The studio lights the movement but isn't seen: the
background stays plain dark gray. This page is the studio light alone, as Lighting → Ambient
Occlusion and Lighting → Lamp Shadows off (with ray tracing off) and `--ray-tracing off
--ambient-occlusion off --lamp-shadows off` give it: parts don't shadow or reflect each other.
Ambient occlusion darkens the gaps ([Ambient occlusion](ambient-occlusion.md)), the softbox and
lamps cast shadows ([Cast shadows](cast-shadows.md)); ray tracing adds shadows and reflections
([Ray tracing](ray-tracing.md)), from the same materials.

![The back at 10:08:30](../images/materials-back.png)

## How to use it

Nothing to set: ambient occlusion, cast shadows and ray tracing all build on it; Lighting → Ambient
Occlusion and Lighting → Lamp Shadows off, with ray tracing off, show it alone.

## How it works

- **Materials** (`Material`, Renderer) use Filament's standard model
  ([Filament docs](https://google.github.io/filament/Filament.md.html), "Parameterization"): a
  base color, metallic (1 or 0), perceptual roughness, and for non-metals a reflectance
  (0.16 · reflectance² at normal incidence). `MovementScene` picks each part's material from its
  metal (`TrainPart.Metal`) and, for the frame, from whether it is the main plate; the plate,
  bridges and wheels also carry a machined finish ([Finishes](finishes.md)):

  | Part | Material | Roughness |
  |---|---|---|
  | Wheels, barrel, balance (brass) | gold metal, Filament sRGB (1.00, 0.85, 0.57) | 0.3 |
  | Pinions, arbors, settings (steel) | iron metal, Filament sRGB (0.77, 0.78, 0.78) | 0.15 |
  | Main plate | rhodium metal, linear (0.79, 0.77, 0.74) | 0.45 |
  | Bridges and cock | rhodium metal | 0.28 |
  | Screws, hands, hairspring (blued steel) | steel under a 60 nm oxide film ([Blued steel](blued-steel.md)); with bluing off, screws steel, hands and hairspring metal linear (0.18, 0.38, 0.95) at 0.25 | 0.15 |
  | Jewels, pallet stones, impulse pin | non-metal, deep red, reflectance from n = 1.76; clear ruby when ray-traced ([Ruby jewels](ruby.md)) | 0.05 |
  | Dial | non-metal, white (0.80, 0.80, 0.78), reflectance 0.5 | 0.12 |
  | Printing | non-metal, near black | 0.35 |

- **The studio** is Poly Haven's "Studio Small 09" (`Sources/Renderer/Resources/`, 2048 × 1024,
  Radiance `.hdr`, CC0: [ASSETS.md](../../ASSETS.md)), an equirectangular image keeping real light
  levels: its lamps are over 500 times brighter than its average (its two brightest are split
  off for the ray tracing's aimed shadow rays, step 13a: [Ray tracing](ray-tracing.md); with its
  softbox they cast shadows without ray tracing, step 13b-1: [Cast shadows](cast-shadows.md)). `StudioEnvironment` loads it
  once through ImageIO as 32-bit floats and prepares it at start-up on the GPU
  (`Environment.metal`), by Karis's split sum as Filament uses it:
  - **blurred studio:** six mip levels of 1024 × 512 down, level i the studio as reflected by
    roughness i / 5: level 0 is the studio's own 1024 × 512 mip, and each texel of levels 1–5
    comes from 512 GGX samples; filtered importance sampling (reading the
    source at a coarser level where samples are sparse) keeps the small lamps from speckling;
  - **DFG table:** 128 × 128, how much a surface reflects for each viewing angle and roughness,
    in Filament's multiple-scattering form, 1024 samples a texel;
  - **diffuse light:** nine spherical-harmonic terms (Ramamoorthi and Hanrahan, 2001), summed on
    the CPU from the studio's 256 × 128 mip level.
  The image's top row is straight up (+Y, towards 12 o'clock), and the studio is turned
  `FrameRenderer.environmentTurn` (1.0 rad) about +Y, then, with Lighting → Moving Light, further
  about +Z ([Moving light](moving-light.md); `inStudio` in `MeshShading.h`). `EnvironmentMapping.h` holds the
  direction-to-image mapping the shaders use (`Environment.metal`, `Shaders.metal`,
  `RayTracing.metal`, and `StudioLight.h`, which `AmbientOcclusion.metal` includes); `StudioEnvironment.irradianceTerms` repeats it
  in Swift.
- **Shading** (`StudioLight.h`, `studioLight`, called by `meshFragment` and `meshMotionFragment` in `Shaders.metal` and by the occluded
  versions in `AmbientOcclusion.metal`): the specular part reads the blurred studio in
  the reflected direction at the level for the surface's roughness, times the DFG term, with
  Filament's energy compensation so rough metals don't go dark; the diffuse part (non-metals)
  is the base color times the spherical-harmonic light, times one less what the specular part
  reflects.
- **Two passes** (`FrameRenderer.renderFrame`): the meshes are lit into a half-float image
  (`rgba16Float`, one per target size, kept in `sceneTargets`), then one screen-covering
  triangle tone-maps it into the sRGB target: exposure 1.15, then Khronos PBR Neutral, which
  leaves colors below about 0.76 unchanged apart from a small offset (at most 0.04) and rolls
  brighter ones off towards white. Without antialiasing (and without MetalFX, which carries it
  too: [Ray tracing](ray-tracing.md)), pixels no mesh covered (alpha 0) get the background
  color exactly. With it (the default) the lit image is first supersampled
  (stills) or antialiased over time (the window), and the background rides in the light as
  `FrameRenderer.backgroundLight`, within a level of its color
  ([Antialiasing](antialiasing.md)).

## Files

- `Sources/Renderer/Material.swift`, `StudioEnvironment.swift`, `Environment.metal`,
  `EnvironmentMapping.h`, `StudioLight.h`, `MeshShading.h` (material rules shared with the ray tracing),
  `Shaders.metal`, `FrameRenderer.swift`,
  `Resources/studio_small_09_2k.hdr`
- `Sources/LepineApp/MovementScene.swift` (which part gets which material)
- `Tests/RendererTests/MaterialTests.swift`, `MaterialCheckTests.swift`, `OffscreenImageTests.swift`;
  `Tests/AppTests/ReferenceImageTests.swift`

## How it was checked

- `MaterialTests`: a rough steel slab's brightness varies under a third as much as a smooth
  one's (the blur works); a gold slab reflects much less blue for its red than a glossy black
  non-metal (metals tint, non-metals don't); for the six axis directions, the nine diffuse
  terms (from a 128 × 64 sample of the studio) give within 15% of the six directions' average
  of a direct sum over the same sample; the studio's top eighth (ceiling) is
  under a fifth as bright as the band above the horizon (read the right way up); the decoded
  studio keeps values over 50 (its lamps).
- `OffscreenImageTests`: the background still comes out at its stored sRGB value; a slab in
  view is drawn lit; a scene with an impossible material (a negative oxide film) is refused.
- `MaterialCheckTests`: `Material.problems` finds nothing in typical materials and
  catches each impossible value (a color, metallic, roughness, reflectance, anisotropy or
  fluorescence outside 0…1, a negative or NaN film, negative or NaN absorption, fluorescence on an
  opaque material). The renderer refuses a scene whose materials have problems.
- `ReferenceImageTests`: all five stored images re-made at 10:08:30 and shown to the owner
  before replacing them (step 7a); since step 7b-1, `back-ring-studio` is this lighting, with
  the softbox's and lamps' cast shadows since step 13b-1 ([Cast shadows](cast-shadows.md)).
- Faults planted one at a time, each failing its test: the blurred studio always read at
  level 0 (`roughSurfaceBlursTheStudio`); f0 fixed at 4% for metals too
  (`metalTintsItsReflectionsButANonMetalDoesNot`); the diffuse sum's directions turned upside
  down (`diffuseLightMatchesTheStudioSummedDirectly`) (one-off, step 7a).
- The studio turn and exposure were chosen from renders at turns 0, 1.0, 1.4, 1.57, 1.9, 2.4,
  3.14 and 4.71 rad and exposures 1 to 1.3, back and dial views (one-off, step 7a).
- The window opened with the new materials, two captures 1.5 s apart differed, and it printed
  nothing (one-off, step 7a).

## Not checked

- How the reflections move while orbiting: tried by hand, as desktop-control tools can't drive
  the bare executable.
- The start-up time the prefiltering adds: not measured. GPU times per mode:
  [Performance](performance.md). A whole `--render` from the release build took about 2 seconds.
- The shader's spherical-harmonic sum against `irradianceTerms`' (only the Swift side is tested).

## Known limits

- No shadows or reflections between parts: gaps are lit as brightly as open faces. Ambient
  occlusion darkens them ([Ambient occlusion](ambient-occlusion.md)); ray tracing adds shadows and
  reflections ([Ray tracing](ray-tracing.md)).
- Ruby is opaque in the studio light; ray-traced, it is clear ([Ruby jewels](ruby.md)). Machined
  finishes: [Finishes](finishes.md).
- Near straight up and down, the blurred studio's sampling uses the average texel size, though
  the image's texels are smaller there: rough reflections facing the poles may be a little
  noisier.
- Each window size in use keeps its own half-float image; past four sizes at once (five windows
  of different sizes) they evict each other every frame.
- Curved polished parts sparkled as they moved (specular aliasing); geometric specular
  antialiasing widens their highlights ([Antialiasing](antialiasing.md)).
- Much of the studio is dark (its ceiling and the room behind the backdrop), so a polished face
  that mirrors those parts comes out dark; the turn was chosen to suit the back and dial views.

## Decisions

- **Image-based light only, from a photographed studio,** not lights placed in code: a macro
  product photo is lit by softboxes, and reflections of a real room make metal read as metal.
  Poly Haven's "Studio Small 09", 2k, CC0 (owner chose 2k over 1k, 2026-12-05; step 7a).
- **Rhodium-plated plates and bridges with gilt wheels,** as most ETA 6497s, so the wheels stand
  out (owner, 2026-12-05). Main plate rougher than the bridges so their edges show without
  shadows (step 7a).
- **Equirectangular mip levels, not a cube map,** for the blurred studio: sampled with an
  explicit level, the seam needs no care, and there are no face conventions to get wrong
  (step 7a).
- **Khronos PBR Neutral tone mapping,** made for product rendering: base colors below 0.76 pass
  unchanged but for a small offset, where ACES would shift and desaturate them (step 7a).
- **Studio turned 1.0 rad, exposure 1.15,** chosen by eye: at 0 the polished winding wheels
  mirror a dark part of the studio and come out black from the back (step 7a).
- **The studio is decoded as 32-bit floats and its diffuse light summed from a 256 × 128 mip,**
  not converted or summed on the CPU at full size, so start-up stays short (step 7a).

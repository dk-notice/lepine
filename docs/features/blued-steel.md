# Blued steel

## What it does

The 11 screw heads, the three hands and the hairspring are blued steel. That is polished steel
heated until a thin film of oxide grows on it. Light reflected from the top of the film and from
the steel beneath interferes, which turns the steel a deep blue. Seen at a slant, the two
reflections' paths differ by less, and the color slides from blue towards purple. Close to grazing, the reflection
pales towards the steel's own color.

![Blued screws on the barrel and train-wheel bridges](../images/blued-steel-back.png)
![Blued hour and minute hands over the dial-side perlage](../images/blued-steel-dial.png)

## How to use it

**Movement → Finishes → Blued Steel** switches it, on by default, kept between launches. Off gives the
look from before step 7c-2: plain polished steel screws, and hands and hairspring in a plain
glossy light blue.

```
swift run Lepine --render frame.png --finishes cotes,perlage,graining   # no bluing
```

`--finishes` takes `bluing` among its names; `all` (the default) includes it and `none` leaves it
out ([Finishes](finishes.md)).

## How it works

- **A material with a film** (`Material.filmThickness`, nanometers; 0 for none).
  `Material.bluedSteel(roughness:)` is polished steel (`Material.steel`) under a film of
  `Material.bluingFilmThickness`, 60 nm. `MovementScene` gives it to every part whose metal is
  `.bluedSteel`: the screws (`Screws.Screw.part`), the hands (`Hand`) and the hairspring. All use
  roughness 0.15, like the plain steel parts.
- **The film's Fresnel term** (`filmReflectance` in `MeshShading.h`) follows Belcour and Barla,
  "A Practical Extension to Microfacet Theory for the Modeling of Varying Iridescence"
  (SIGGRAPH 2017), as glTF's `KHR_materials_iridescence` and the Khronos glTF Sample Viewer
  evaluate it:
  - reflections at the film's top and at the steel, each by Schlick's approximation;
  - the first two orders of interference, from the optical path difference
    2 · n · thickness · cos θ inside the film;
  - the result summed over the visible spectrum in closed form, using Gaussian fits of the CIE
    1931 color-matching functions, then converted to linear sRGB.

  The film's refractive index is magnetite's, 2.42, taken as clear (no absorption), as glTF does.
  The steel's index is worked out from its f0.
- **In the split sum:** for a surface with a film, the film's reflectance at the viewing angle
  takes the place of the whole Fresnel term. The reflection weight is F · dfg.y instead of
  Filament's mix(dfg.x, dfg.y, f0), and the same F goes into the energy compensation
  (`specularWeight`). Every lighting uses that one function: the studio light (`StudioLight.h`,
  with or without ambient occlusion), the ray-traced surface pass and paths (`RayTracing.metal`),
  and MetalFX's specular albedo.
- **In the ray tracing:** the visible surface's film thickness rides in the alpha of the
  G-buffer's diffuse color (a half float, exact for whole nanometers up to 2048). A part hit by
  a reflection ray reads it from `InstanceData`.
- **The steel under the film is a shader constant** (`steelUnderFilm`, `Material.steel` as linear
  RGB, its match checked by `LayoutCheckTests`), not the material's f0. The ray tracing reads f0 from a half-float G-buffer, and the
  film's red is a near-cancelling sum: that rounding alone made the traced and studio images
  differ by 4 levels in dark red.

Face-on and slanted colors from the model, as sRGB 0–255 (the reflectance itself, before light
and tone mapping):

| Film | Face on | 60° off the normal | 80° off |
|---|---|---|---|
| 50 nm | (89, 71, 73) brown-gray | (115, 89, 62) | (170, 144, 119) |
| 55 nm | (35, 54, 102) slate purple | (80, 64, 81) | (146, 125, 128) |
| **60 nm** | **(0, 63, 132) deep blue** | (3, 52, 111) | (117, 115, 150) |
| 70 nm | (0, 114, 175) teal | (0, 90, 162) | (61, 134, 197) |
| 80 nm | (63, 158, 193) light blue | (0, 141, 190) | (83, 177, 223) |

## Files

- `Sources/Renderer/MeshShading.h` ("Blued steel": `filmReflectance`, `filmSensitivity`,
  `specularWeight`, `steelUnderFilm`), `StudioLight.h`, `RayTracing.metal`, `Material.swift`,
  `FrameRenderer.swift` (`DrawUniforms`), `SceneAccelerationStructures.swift` (`InstanceData`)
- `Sources/LepineApp/MovementScene.swift` (which part is blued), `Finishes.swift` (`.bluing`),
  `LepineApp.swift` (the menu item), `RenderCommand.swift`
- `Sources/Movement/Screws.swift` (screw heads are `.bluedSteel`)
- `Tests/RendererTests/BluedSteelTests.swift`, `RayTracingTests.swift`;
  `Tests/AppTests/FinishAssignmentTests.swift`, `RenderCommandTests.swift`,
  `ReferenceImageTests.swift`

## How it was checked

- `BluedSteelTests` compares a blued floor and a plain steel floor seen from the same place, channel by channel:
  - face on, the blued one reflects blue at over 0.2 of the steel's, red under a tenth of its blue, green under half;
  - at 80° off the normal, red's share of blue rises by over 0.1 (`bluedSteelTurnsPurpleAtASlant`);
  - `noFilmIsPlainSteel`: a film of 0 gives the same material as plain steel (no rendering).
- `RayTracingTests`: a blued floor (roughness 0.05) gives the same image ray-traced as with the
  studio light alone, within 2 levels, seen straight down and from 45°.
- `FinishAssignmentTests.screwsHandsAndHairspringAreBlued`: with bluing on, all 11 screws, the 3
  hands and the hairspring carry the film and nothing else does; with it off, the screws are
  plain steel and the hands the step 7a light blue. `RenderCommandTests`: `--finishes bluing`.
- `ReferenceImageTests`: all seven stored images re-made with blued steel and shown to the
  owner before replacing them (owner approved, 2026-12-06).
- Faults planted one at a time, each failing its test: the film ignored in `specularWeight`
  (`BluedSteelTests`); the G-buffer writing 1 instead of the film thickness (`RayTracingTests`)
  (one-off, step 7c-2).
- The film thickness was chosen from the table above and from renders: 72 nm (Constable's
  measured first-order blue on iron, Proc. R. Soc. A 117, 1928) came out teal in this model, so
  60 nm (one-off, step 7c-2).
- Stills from the back and dial side, close-ups of the screws and the hairspring, the window
  (two captures 1.5 s apart differed, 116 fps at 4080 × 2422 ray-traced, nothing printed),
  bluing off, and the MetalFX denoiser around a blued screw: all looked right (one-off, step
  7c-2).

## Not checked

- How the color moves while orbiting: tried by hand only.
- The model's colors against photographs, beyond judging by eye.
- Whether the film costs frame time: the window ran at 116 fps, not compared with before
  (GPU times per mode: [Performance](performance.md)).

## Known limits

- The film is clear: magnetite's absorption is left out, as in glTF's model. A real blued
  screw's color at a given thickness differs, so the thickness is chosen by eye, not measured.
- The film's Fresnel is taken at the viewing angle for the whole reflection (as glTF does), not
  per reflected direction, so rough blued steel shifts color less than it should.
- A film always lies on steel (`steelUnderFilm`); a film on another metal would need the base
  passed some other way.
- Bluing is all or nothing: the hands can't be a different blue from the screws.

## Decisions

- **Thin-film interference, not a fixed blue,** so the color shifts with angle as real blued
  steel does; Belcour and Barla's model as glTF uses it, a documented standard (step 7c-2).
- **The hands are deep blue too,** like the screws and hairspring, replacing the light blue
  chosen so they read against the background (owner, 2026-12-06; was owner, 2026-12-04).
- **60 nm film,** chosen by eye: deep blue face on in this model (table above) (step 7c-2).
- **All 11 screw heads blued;** the other steel parts (shock settings, regulator, click and
  click spring, ratchet and crown wheels, pinions, arbors) stay polished steel, as on a
  decorated movement (step 7c-2).
- **Off gives the step 7a look** (steel screws, light-blue hands), for comparison (step 7c-2).

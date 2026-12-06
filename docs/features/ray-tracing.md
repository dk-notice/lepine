# Ray tracing

## What it does

`--render` traces the studio's light through the movement with the GPU's hardware ray tracing,
so parts reflect each other and shadow the studio. Steel pinions and arbors mirror the gilt
wheels around them, a wheel shows the wheel below it through its crossings, the glossy dial picks
up a soft reflection of the hands, and gaps, overhangs and meshing teeth go dark. Where nothing is
in the way, a surface looks exactly as it does with the studio light alone
([Materials and lighting](materials-and-lighting.md)).

The window doesn't ray-trace yet: it keeps the studio-only look until step 7b-2, which adds the
MetalFX denoiser needed for a clean image at a few samples a pixel.

![The back at 10:08:30, ray-traced](../images/ray-tracing-back.png)
![The train with the frame off, ray-traced](../images/ray-tracing-train.png)

## How to use it

```
swift run Lepine --render frame.png                       # ray-traced, 256 samples a pixel
swift run Lepine --render frame.png --samples 1024        # cleaner, slower (time not measured)
swift run Lepine --render frame.png --ray-tracing off     # the studio light alone (step 7a)
```

`--samples` takes a whole number from 1 to 16384; with `--ray-tracing off` it is ignored.

## How it works

- **Lighting choice** (`Lighting`, Renderer): `.studio` (step 7a) or `.rayTraced(samplesPerPixel:)`,
  passed to `FrameRenderer.renderFrame` and `renderOffscreen`. `--render` asks for
  `.rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel)` (256) unless told otherwise; the
  window asks for `.studio`. A ray-traced scene with no parts is drawn with `.studio` (there is
  nothing to trace).
- **Acceleration structures** (`SceneAccelerationStructures`): what the ray-tracing hardware
  searches. One per uploaded mesh (its triangles in its own frame), built once on the first
  ray-traced frame, and one per frame placing the meshes drawn in that frame by their
  transforms (instances); the per-frame one holds only a few hundred boxes, so it is rebuilt each
  frame. A buffer of each mesh's vertex and index buffers by GPU address lets the shader read a
  hit triangle's normals; `InstanceData` gives each instance's transform and material.
- **Surface pass** (`RayTracedLighting`, `gBufferFragment` in `RayTracing.metal`): the scene is
  rasterized as usual, but each pixel stores its surface instead of its light: position
  (32-bit floats), normal and roughness, reflectance at normal incidence (f0) and diffuse color
  (half floats). This is a "G-buffer".
- **Tracing** (`traceStudioLight`, a compute kernel): from each pixel's surface it follows random
  paths and averages them:
  - *Reflection:* one ray per path, drawn from the surface's GGX lobe (the spread of
    directions a surface of that roughness reflects into, Filament's model). If it leaves the movement,
    the blurred studio is read along the mirror direction exactly as step 7a does (noise-free);
    if it hits a part, that part is lit the same way, one bounce further, and a path still inside
    the movement after two reflection rays counts as dark. A part seen in a rough reflection is
    treated as at least as rough as the surface showing it (path regularization, Kaplanyan and
    Dachsbacher 2013), which keeps polished neighbors mirroring a lamp from speckling a rough plate.
  - *Diffuse* (non-metals: dial, printing, rubies), on the visible surface and on a hit part: the
    step 7a light, less the studio light (blurred to roughness 0.6) along one cosine-weighted ray
    if that ray is blocked. The open part of the estimate is exact, so open faces carry no noise.
  - Samples: the first two dimensions of each path from the R2 sequence (Roberts, 2018), shifted per
    pixel; the rest from a hash (PCG, a fast
    integer scrambler). The same pixel and sample number always give the same ray,
    so a render repeats exactly.
  - The paths are added up in a 32-bit float image, 16 samples a pixel per command buffer, so a
    long still doesn't trip macOS's GPU watchdog; the tone-mapping pass then reads that image in
    place of the studio-lit one.
- **Shared rules:** `MeshShading.h` holds the vertex layout, the uniforms and Filament's material
  rules used by both `Shaders.metal` and `RayTracing.metal`, so the two lightings agree.
- **Winding:** meshes are wound counterclockwise seen from outside, which is what the rasterizer
  calls front-facing; Metal's intersector calls the same faces clockwise (its default). Rays cull
  back faces, so a ray leaving a surface never stops inside a part.

## Files

- `Sources/Renderer/Lighting.swift`, `RayTracedLighting.swift`, `SceneAccelerationStructures.swift`,
  `RayTracing.metal`, `MeshShading.h`; changes in `FrameRenderer.swift`, `OffscreenImage.swift`,
  `Shaders.metal`, `GPUMesh.swift`
- `Sources/LepineApp/RenderCommand.swift` (`--ray-tracing`, `--samples`)
- `Tests/RendererTests/RayTracingTests.swift`; `Tests/AppTests/ReferenceImageTests.swift`,
  `RenderCommandTests.swift`

## How it was checked

- `RayTracingTests` (scenes of a floor seen straight down, other parts out of view, 64 samples):
  - `rayTracedLightMatchesTheStudioWhereNothingIsInTheWay`: a matte and a polished floor alone,
    ray-traced and studio-lit, differ by at most 2 levels per channel.
  - `aRoofShadowsTheFloorBeneathIt`: under a roof 3 mm up, the floor keeps under 60% of the
    open side's share of its studio-lit light (measured: 33% against 82%).
  - `aPolishedFloorReflectsAPartBesideIt`: a red block beyond the view shows in a mirror floor
    (red over blue 2.5, against 1.0 studio-lit; the test asks for 1.5 times).
  - `anEmptySceneRayTracedIsAllBackground`: a fresh renderer with no meshes.
- `ReferenceImageTests`: five ray-traced cases plus `back-ring-studio` (the step 7a look), re-made
  and shown to the owner before storing. `back-ring-studio` matched the old `back-ring.png`
  exactly, so the studio-only path is unchanged.
- `RenderCommandTests`: `--ray-tracing` and `--samples` parsing.
- Faults planted one at a time, each failing its test: the blocked light not subtracted (roof
  test); every hit treated as a miss (reflection test); the surface pass dropping a metal's color
  (match test); the intersector's winding set back to counterclockwise (reflection test)
  (one-off, step 7b-1).
- The back at 1280 × 800, against one at 1024 samples: 64 samples differ in 235 pixels by more
  than the reference tolerance, 128 in 80, 256 in 7, 512 in none. A whole `--render` at 256
  samples took 1.85 s on an M4 Max, against 1.74 s with `--ray-tracing off` (one-off, step 7b-1).

## Not checked

- Frame rate: the window doesn't ray-trace yet (step 7b-2).
- How close the result is to a full path tracer: there is no reference renderer to compare with.
  Light that bounces more than twice between parts is missing, so deep gaps between polished
  parts are a little darker than in reality.

## Known limits

- Two reflection rays a path; a path still inside the movement after them counts as dark.
- Diffuse light on a part seen in a reflection is shadowed by one ray but not reflected further.
- The studio's lamps cast soft shadows, not crisp ones: blocked light is taken from the studio
  blurred to roughness 0.6.
- Each window size keeps its own set of surface and light images (five, about 56 bytes a pixel);
  past four sizes they evict each other, as the studio-lit images do.
- Ruby refraction, thin-film blued steel and brushed highlights are step 7c.

## Decisions

- **Stills first, the window in 7b-2** (owner, 2026-12-05): a clean real-time image needs the
  MetalFX denoiser and its inputs (motion vectors, camera jitter); averaging many samples gives a
  clean still without them, so the look could be judged first.
- **Surface pass then a compute kernel** (a G-buffer), not rays from the shading pass: shading
  runs once per pixel, not once per overlapping triangle, and 7b-2's denoiser needs the same
  surface images (step 7b-1).
- **Misses read the blurred studio along the mirror direction, and diffuse light is the 7a light
  less what is blocked,** rather than sampling the studio directly: the studio's lamps are over
  500 times its average, and direct samples speckle; this way open faces have no noise and match
  step 7a exactly (step 7b-1).
- **`--ray-tracing on|off` keeps the 7a look reachable**, as the fallback the plan promises; the
  reference case `back-ring-studio` guards it (owner, 2026-12-05).
- **256 samples a pixel for stills:** within 7 pixels of a 1024-sample render at 1280 × 800, for
  0.1 s more than no ray tracing (step 7b-1).

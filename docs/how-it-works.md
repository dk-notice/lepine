# How it works

For a reader who knows programming but not this project.

## Terms

Watch parts, in the order power flows through them:

- **Mainspring and barrel:** the coiled spring that stores energy, inside a toothed drum (the
  barrel) that turns slowly as the spring unwinds.
- **Going train:** the chain of wheels from the barrel to the escapement: center wheel, third
  wheel, fourth wheel, escape wheel. Each **wheel** (the large gear) drives the next one's
  **pinion** (a small gear on the same axle). A pinion's teeth are called **leaves**.
- **Arbor:** a wheel's axle. Its ends, the **pivots**, turn in **jewels** (ruby bearings).
- **Center wheel:** turns once an hour. The **cannon pinion**, a friction fit on its arbor,
  carries the minute hand; the friction is what lets the hands be set without stopping the train.
- **Fourth wheel:** turns once a minute; carries the small-seconds hand.
- **Escapement:** the escape wheel and **pallet fork**, which let the train advance in small steps,
  one per beat of the balance (one escape-wheel tooth for every two beats). The fork rocks between
  two **bankings**; its two ruby **pallet stones** (entry and exit) take turns locking the escape
  wheel's **club teeth**. Lock, impulse, drop, draw and recoil:
  [escapement.md](features/escapement.md).
- **Balance wheel and hairspring:** the oscillator that keeps time, swinging back and forth.
  Each swing is a **beat**; the ETA 6497-2 modeled here makes 21,600 beats an hour (6 a
  second; the 6497-1 makes 18,000). The balance's **impulse pin** drives the fork; its **safety
  roller** and the fork's **guard pin** keep the fork in place between beats. The hairspring
  **breathes**: its coils close up and open out as the balance swings. Roller table, crescent,
  collet: [balance.md](features/balance.md); the hairspring's stud and regulator pins, the
  ratchet and crown wheels and the click: [frame.md](features/frame.md).
- **Motion works:** the small gears under the dial (cannon pinion, minute wheel, hour wheel) that
  turn the hour hand once for every twelve turns of the minute hand. The **minute wheel** turns
  on a **stud**, a short fixed post on the main plate; the **hour wheel** turns loose round the
  cannon pinion and carries the hour hand.
- **Breguet hand:** a slim hand with a hollow ring (the "moon") near its tip, then a short spear
  to the point. The hour and minute hands here are Breguet hands.
- **Plates and bridges:** the frame. The **main plate** is the base; **bridges** and the
  **balance cock** are screwed onto it and hold the other end of each arbor. The **pallet
  bridge** sits under the balance and holds the pallet arbor. A **sink** is a pocket cut into
  the plate for a wheel; a **relief**, a bridge's underside cut away over one; a **screw sink**,
  the round pocket a screw's head sits in.
- **Jewels:** synthetic rubies the pivots turn in, hard and smooth so neither wears. A **hole
  jewel** is a ring the pivot passes through, with an **oil sink**, a cup holding a drop of oil;
  a **cap jewel** is a disc beyond it that takes the pivot's end. The 6497 has 17 jewels,
  counting the impulse pin and the pallet stones.
- **Shock setting** (Incabloc on the 6497-2): the steel setting at each end of the balance staff
  holding its hole and cap jewels, kept in by a **lyre spring**, so a knock moves the jewels
  instead of breaking the staff's thin pivots.
- **Winding wheels:** the crown wheel and ratchet wheel that wind the mainspring from the crown.
- **Dial**, **chapter ring** and **subdial:** the dial carries the printing the time is read
  from; a chapter ring is a dial that is only its outer band, carrying the numerals; the
  subdial is the small dial for the seconds hand. A **railway minute track** is two thin circles
  with a tick for every minute between them.
- **Lépine layout:** a pocket-watch layout with the small-seconds dial directly opposite the
  crown.

Code terms:

- **Watch time** (`WatchTime`): the dial reading, as seconds since local midnight. Every part's
  angle is computed from it.
- **Calibre** (`Calibre`): one movement design (the ETA 6497: `Calibre.eta6497`), as data:
  its arbors, parts, meshings, escapement, hairspring, frame parts and tree of frames. Shared
  rules move any calibre: `GearTrain` (ratios, directions, phases), `LeverEscapement` (the
  beat, the fork, the escape wheel against the stones), `HairspringLayout`.
  [calibres.md](features/calibres.md).
- **Arbor** (`Arbor`): one of a calibre's axles, by name (going train, motion works, the pallet
  arbor, which rocks rather than turns, and the balance staff, which swings), with everything fixed to it; a **train part** (`TrainPart`) is one piece on it (wheel, pinion,
  arbor, drum, pipe, hand, a piece of the pallet fork or the balance), with a **mounting angle** for a piece set at an angle on it (a hand).
- **Placement** (`Placement`): one frame of a calibre's tree of frames, placed in a parent
  frame, fixed or turning with an arbor; each part is given in its arbor's frame. The root is
  the main plate's frame. `Watch` is the 6497 under its pre-calibre names.
- **Hand** (`Hand`, `HandSpec`): one of the three hands, its arbor, measurements and the angle it
  points at, clockwise from 12 seen from the dial.
- **Dial style** (`Dial.Style`): ring, full or none. `Dial` holds the dial's sizes and layout;
  `DialShape` builds its meshes and `Lettering` turns text into outlines.
- **Watch clock** (`WatchClock`): the App's source of each frame's time: the real time, or in
  a time running slower or faster (the Time menu, 1/1000 to ×3600), or paused ([speed.md](features/speed.md)).
- **Control channel** (`ControlChannel`, `ControlCommand`, `RemoteControl`): with `--control`,
  a local socket taking text commands that do what the menus, the mouse and the statistics
  overlay do; `ViewSettings` holds the View settings' keys shared with the menus.
- **Display link** (`CADisplayLink`): macOS's per-refresh timer; it draws the window at Performance →
  Frame Rate's pace and gives each frame its **target**, the refresh it is meant for.
- **Presentation delay** (`PresentationDelay`): how long after its target a frame really reaches
  the screen (25 ms at 120 fps in a window), learned from Metal; each frame is posed for target
  plus delay. **Frame check** (`FrameCheck`): the control channel's `frames`, how well frames
  kept up.
- **Orbit camera** (`OrbitCamera`): the viewer's position round the movement, as yaw, pitch and
  distance from a target point, changed by dragging and zooming; panning moves the target.
- **Beat count:** whole beats since midnight on the dial. **Train beats**
  (`LeverEscapement.trainBeats(at:)`) adds the fraction the escape wheel has moved during a beat;
  every train angle is computed from it.
- **Lift:** the 8.3 ms of each beat while the balance is within ±22° of center and the
  escapement moves; it ends on the beat.
- **Phase:** an arbor's angle at beat 0, chosen so meshing teeth interlock.
- **Wheel spec** (`WheelSpec`): a wheel's or pinion's measurements (teeth, module, thickness,
  spokes, rim,
  hub, arbor hole). **Outline:** a flat shape with holes; **extrusion:** pushing it out into a
  slab, the way every wheel, plate and bridge is built.
- **Pose** (`Calibre.pose(at:)`): the angle of every arbor at one moment, the pallet fork's
  and the balance's included; with the tree of frames it places every part. Computed from the time, never accumulated frame by frame.
- **Frame part** (`FramePart`): a plate, bridge, jewel, shock setting or screw, fixed, as a
  stack of **slabs**: each a flat region between two heights, often found from an outline less
  its **cuts** (`FramePart.Cut`), regions removed between two heights. A **flat region** (`FlatRegion`) is circles and polygons joined,
  overlapped and cut, with a signed distance (negative inside); Geometry traces it into
  outlines by marching squares (`RegionContour`). A **turned** part (`FramePart.Turning`, the
  jewels) is a stack of rings about an axis, drawn by spinning its cross-section (`TurnedShape`)
  as one closed surface; its slabs are its rings.
- **Module (gear):** tooth size; pitch diameter = module × number of teeth.
- **Pitch circle:** the circle on which two meshing wheels touch; their centers sit the sum of
  their pitch radii apart. **Addendum** and **dedendum:** how far a tooth reaches above and below
  it, to the tip and to the root.
- **Ogive:** the pointed-arch tip of a watch-wheel tooth, the shape watch gears use instead of the
  involute of machine gears (NIHS 20-02, the Swiss watch-industry standard).
- **Physically based material** (`Material`): a surface described by base color, metallic,
  roughness and reflectance, lit the way real light behaves (Filament's model).
- **HDRI, studio environment** (`StudioEnvironment`): a 360° photograph that keeps real light
  levels, lighting every part from all directions (image-based lighting); **prefiltered**: blurred
  ahead of time for each roughness. **Lamps** (`StudioLamps`): its two brightest spots, split off
  so the ray tracing can aim shadow rays at them (step 13a). **Shadow lights** (`ShadowLights`):
  its softbox and two lamps, split off so they cast shadows without ray tracing (step 13b-1).
- **Shadow map** (`ShadowMaps`): a picture of the scene's depth seen from a light; a point
  farther from the light than the map's depth there is in shadow. **PCSS** (percentage-closer
  soft shadows): softening a shadow's edge by how far the blocker is and how wide the light.
- **Ray tracing** (`RayTracedLighting`): following rays from each visible surface through the
  scene on the GPU's ray-tracing hardware, to find what it reflects and what blocks its light.
  **Acceleration structure** (`SceneAccelerationStructures`): the boxes-within-boxes index of the
  scene's triangles the hardware searches. **G-buffer:** images holding each pixel's surface
  (position, normal, colors) instead of its light, for a later pass to light.
- **Machined finishes** (`Material.Finish`; switched with bluing in `Finishes`): patterns of fine grooves on a part's flat
  faces. **Côtes de Genève:** parallel stripes of arc-shaped grooves; **perlage:** overlapping
  circular spots; **circular graining:** rings round a wheel's axis. **Anisotropy:** a surface
  rougher across its grooves than along them, which stretches its reflections across them.
- **Blued steel** (`Material.bluedSteel`, `Finishes.bluing`): steel under a thin oxide film,
  colored by **thin-film interference**, light reflected from the film's top and from the steel
  beneath cancelling some wavelengths; the color depends on the film's thickness and the
  viewing angle.
- **Clear material** (`Material.absorption`, `Material.clear`): one light passes through when
  ray-traced, as ruby. **Refraction:** light bending as it crosses a face (Snell's law), and
  **total internal reflection** when it meets a face from inside beyond the critical angle.
  **Absorption** (Beer–Lambert): the share of light lost per millimeter inside, per color.
  **Fluorescence:** light absorbed at one color given back at another; ruby's chromium gives
  back green and blue as red.
- **Motion vector:** how far, in pixels, back to where a point was last frame, so earlier frames
  can be reused where the point was. **Temporal accumulation** (`TemporalAccumulation`): a running
  mean of each pixel over recent frames, followed through the motion vectors, which turns a grainy
  one-sample frame into a clean one; longer where nothing can change. **Swept cylinder**
  (`SweptCylinder`): the space a turning part can be in, the cylinder round its axis that holds
  it; window rays that cross one may see it move. **Denoiser** (`TemporalDenoiser`): MetalFX's
  `MTLFXTemporalDenoisedScaler`, Apple's filter doing the same with its own rules. **Scaler**
  (`TemporalScaler`): MetalFX's `MTLFXTemporalScaler`, which enlarges a frame traced smaller
  than the window, rebuilding detail from earlier frames through the jitter and motion vectors.
  **Jitter:** shifting the camera by a fraction of a pixel each frame, so the samples cover each
  pixel and edges come out smooth. **Frame history** (`FrameHistory`): one window's record of its
  previous frame.
- **Antialiasing:** smoothing the stair steps along edges. **Supersampling** (`Supersampling`):
  drawing a still at several points inside each pixel and averaging. **Temporal antialiasing**
  (`TemporalAntialiasing`): jittering window frames and blending each into the picture so far
  through the motion vectors. **Specular antialiasing:** widening a highlight where the surface
  curves within a pixel.
- **Depth of field** (`DepthOfField`): how much in front of and behind the focus looks sharp
  through a lens. Each point out of focus spreads into a disc, its **circle of confusion**, wider
  the farther it is from the focus and the wider the lens's aperture (the smaller its
  **f-number**, `Camera.fNumber`).
- **Tone mapping:** squeezing the scene's light levels, which run far past what a screen shows,
  into the screen's range without flattening highlights.
- **Crossings:** a watchmaker's word for a wheel's spokes; the openings between them are windows.

## Folders

| Folder | Holds |
|---|---|
| `Sources/Movement/` | Watch time, calibres and their tree of frames, the shared gear-train, escapement and hairspring rules, wheel and hand specs, the going train's and motion works' layout, the escapement and pallet fork, the balance and hairspring, every arbor's angle, the hands, the dial's layout, the frame (plates and bridges as flat regions, with the jewels, shock settings and screws) |
| `Sources/Geometry/` | Mesh generation: outlines, triangulation, extrusion, wheel, hand, train-part, hairspring, dial and frame shapes (turned parts on a lathe), region tracing (marching squares), text outlines |
| `Sources/Renderer/` | Metal renderer: shaders, materials, the studio environment, its prefiltering, its turn (`StudioTurn`: its set place and the moving light), its lamps (`StudioLamps`) and its shadow lights and maps (`ShadowLights`, `ShadowMaps`) (`Resources/` holds the studio image), ray tracing (and MetalFX's enlarging of a frame traced smaller), screen-space ambient occlusion, antialiasing (supersampling, temporal antialiasing, motion vectors), depth of field, tone mapping, camera, uploaded meshes, offscreen images, each pass's GPU time from the timestamp counters |
| `Sources/LepineApp/` | The app: window, Movement → Dial, Movement → Frame, Movement → Finishes, Lighting → Ray Tracing, Lighting → Lamp Shadows, Lighting → Moving Light (`MovingLight`: the studio's turn over time), Lighting → Denoiser, Performance → Ray Tracing Paths (`PathBudget`: as many paths a pixel as the GPU has time for), Performance → Resolution Scaling (`ResolutionBudget`: a smaller picture traced when the frame rate falls well short), Lighting → Ambient Occlusion, Image → Antialiasing, Image → Depth of Field, Performance → Frame Rate (`FrameRate`), the Time menu, View → Reset View and View → Show Statistics, `--render`, `--video` (`VideoCommand`, `Movie`, `MovieWriter`), File → Export Video… (`VideoExportSheet`, `VideoExportChoices`, `ExportEstimate`, `VideoExport`, `DockProgress`); the window menus and the control channel act on (`FrontWindow`); the About panel (`AboutPanel`, which holds the version); the statistics overlay (`FrameStatistics`, `StatisticsOverlay`, and the Mac's readings: `MacReadings`, `PowerReport`); frame timing (`PresentationDelay`, `FrameCheck`); the clock and the Time menu (`WatchClock`); the orbit camera and its mouse input; the control channel (`ControlChannel`, `ControlCommand`, `RemoteControl`, `ViewSettings`) |
| `Tests/` | Swift Testing suites, one target per module (Movement, Geometry, Renderer, App); reference images in `Tests/AppTests/References/` |
| `scripts/` | `test.sh` (build and test; `--no-gpu` skips the suites in `gpu-tests.txt`), `check-docs.py` (doc checks), `measure-cad.py` (measurements from the CAD model), `render-references.sh` and `compare-images.swift` (new reference images, compared as the test compares them), `settling-time.swift` (how fast a control-channel recording comes close to a still), `measure-performance.py` (every mode's watts, pass times and settling, over the control channel), `template.py` (keeps the shared workflow text in step with the project template), `make-app.sh` (`build/Lepine.app`, with its version and an icon made by `make-icon.swift` from a render), `make-release.sh` (a signed, notarized release zip from a tag) |
| `docs/` | Plan, feature pages, how-tos |
| `reference/` | Not in git: CAD models for measuring (`ASSETS.md`) |
| `build/` | Not in git: build output and test logs |

## Layers

Data flows one way, once per frame:

1. **App** reads the clock and the camera input.
2. **Movement** turns the time into a pose for every part of the calibre shown.
3. **Geometry** has already built every part's mesh once at start-up, from Movement's specs.
4. **Renderer** draws each mesh with its part's transform from the pose and its material.

The rules that keep these apart are in `CLAUDE.md`, "Architecture (fixed)".

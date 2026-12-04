# How it works

For a reader who knows programming but not this project.

## Terms

Watch parts, in the order power flows through them:

- **Mainspring and barrel:** the coiled spring that stores energy, inside a toothed drum (the
  barrel) that turns slowly as the spring unwinds.
- **Going train:** the chain of wheels from the barrel to the escapement: center wheel, third
  wheel, fourth wheel, escape wheel. Each **wheel** (the large gear) drives the next one's
  **pinion** (a small gear on the same axle).
- **Arbor:** a wheel's axle. Its ends, the **pivots**, turn in **jewels** (ruby bearings).
- **Center wheel:** turns once an hour. The **cannon pinion**, a friction fit on its arbor,
  carries the minute hand; the friction is what lets the hands be set without stopping the train.
- **Fourth wheel:** turns once a minute; carries the small-seconds hand.
- **Escapement:** the escape wheel and **pallet fork**, which let the train advance in small steps,
  one per beat of the balance (one escape-wheel tooth for every two beats).
- **Balance wheel and hairspring:** the oscillator that keeps time, swinging back and forth.
  Each swing is a **beat**; the ETA 6497 makes 18,000 beats an hour (5 a second).
- **Motion works:** the small gears under the dial (cannon pinion, minute wheel, hour wheel) that
  turn the hour hand once for every twelve turns of the minute hand.
- **Plates and bridges:** the frame. The **main plate** is the base; **bridges** and the
  **balance cock** are screwed onto it and hold the other end of each arbor.
- **Winding wheels:** the crown wheel and ratchet wheel that wind the mainspring from the crown.
- **Lépine layout:** a pocket-watch layout with the small-seconds dial directly opposite the
  crown.

Code terms:

- **Watch time** (`WatchTime`): the dial reading, as seconds since local midnight. Every part's
  angle is computed from it.
- **Pose:** the angle (and for the pallet fork and balance, the swing) of every moving part at
  one moment. Computed from the time, never accumulated frame by frame.
- **Module (gear):** tooth size; pitch diameter = module × number of teeth.

## Folders

| Folder | Holds |
|---|---|
| `Sources/Movement/` | Watch time; part specs and poses (from step 3) |
| `Sources/Geometry/` | Mesh generation (empty until step 2) |
| `Sources/Renderer/` | Metal 4 renderer, offscreen images; shaders from step 2 |
| `Sources/LepineApp/` | The app: window, `--render`; clock from step 3, camera from step 4 |
| `Tests/` | Swift Testing suites, one target per library module (Movement and Renderer; Geometry from step 2) |
| `scripts/` | `test.sh` (build and test), `check-docs.py` (doc checks) |
| `docs/` | Plan, feature pages, how-tos |
| `reference/` | Not in git: CAD models for measuring (`ASSETS.md`) |
| `build/` | Not in git: build output and test logs |

## Layers

Data flows one way, once per frame:

1. **App** reads the clock and the camera input.
2. **Movement** turns the time into a pose for every part.
3. **Geometry** has already built every part's mesh once at start-up, from Movement's specs.
4. **Renderer** draws each mesh with its part's transform from the pose and its material.

The rules that keep these apart are in `CLAUDE.md`, "Architecture (fixed)".

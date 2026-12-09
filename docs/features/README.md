# Features

<!-- template:start intro -->
One page per feature. Every page has the same sections (copy [_template.md](_template.md)):

- **What it does**, with a picture or an example where one helps
- **How to use it**: a short walk-through
- **How it works**: the idea, in a few paragraphs
- **Files**: where the code is
- **How it was checked**: the tests, and what was looked at by hand
- **Not checked**: what no test covers
- **Known limits**
- **Decisions**: the choices a later change could undo by mistake, each with its reason and the
  step that made it

For the terms and how the code is laid out, see [how-it-works.md](../how-it-works.md).
<!-- template:end intro -->

## The pages

| Page | Covers |
|---|---|
| [App window and offscreen render](app-and-render.md) | The window, `--render` and `--time`, the Metal frame loop and shaders, the scene, the time a watch shows |
| [Video export](video-export.md) | `--video` and File → Export Video… (⌘E): a movie of the movement, each frame a `--render` still at its own moment; slow motion, a camera orbit, H.264, HEVC or ProRes; an estimate, progress and Cancel in the app |
| [Performance](performance.md) | What each mode costs full screen on an M4 Max: GPU watts, clock, pass times, settling after a camera move; `scripts/measure-performance.py` |
| [Control channel](control-channel.md) | `--control`: the running app takes text commands over a local socket to set View options, read frame rate and GPU time, move the camera, save screenshots and read the time |
| [Wheel geometry](wheel-geometry.md) | Toothed wheels and pinions: tooth profiles, outlines, triangulation, extrusion |
| [Going train](going-train.md) | The train's tooth counts, measured layout, and angles stepping from the beat count; `scripts/measure-cad.py` |
| [Motion works and hands](motion-works-and-hands.md) | The 12:1 gearing for the hour hand, measured from the CAD model; the Breguet hour and minute hands and the small-seconds hand, and their angles |
| [Escapement](escapement.md) | The club-toothed escape wheel and pallet fork, the beat's timing from the balance's swing, the wheel stopped by the stones |
| [Balance and hairspring](balance.md) | The balance, its rollers and impulse pin driving the fork, the breathing hairspring |
| [Speed](speed.md) | Slow motion, fast motion and pause: the Time menu, Faster (⌘]) and Slower (⌘[), from 1/1000 to ×3600 |
| [Dial](dial.md) | The ring, full or no dial, its printing from glyph outlines, Movement → Dial and `--dial` |
| [Calibres](calibres.md) | Several movements in one app: what a calibre holds, the shared gear-train and escapement rules, the tree of frames parts are placed in |
| [Materials and lighting](materials-and-lighting.md) | Physically based materials (gilt, rhodium, steel, ruby, enamel), the photographed studio that lights them, tone mapping |
| [Ray tracing](ray-tracing.md) | Parts reflecting each other and shadowing the studio, by hardware ray tracing, in the window and `--render`; the studio's lamps casting shadows away from them; temporal accumulation and MetalFX; Lighting → Ray Tracing, Lamp Shadows and Denoiser, `--ray-tracing`, `--reflections`, `--lamp-shadows`, `--denoiser`, `--samples` |
| [Resolution scaling](resolution-scaling.md) | Ray-traced window frames traced smaller and enlarged by MetalFX's temporal scaler when the frame rate falls well short; Performance → Resolution Scaling (Off, Dynamic, 50%, 33%), `--scaling` |
| [Antialiasing](antialiasing.md) | Smooth edges: stills supersampled at 16 points a pixel, window frames antialiased over time, highlights widened on curved polished parts; Image → Antialiasing, `--antialiasing` |
| [Depth of field](depth-of-field.md) | What is nearer or farther than the point the camera turns round blurred as through a macro lens, from each pixel's depth, after the antialiasing; Image → Depth of Field, `--depth-of-field` |
| [Moving light](moving-light.md) | The studio turning slowly round the movement, its highlights and shadows going round with it; Lighting → Moving Light, `--light-turn` |
| [Cast shadows](cast-shadows.md) | Without ray tracing: the studio's softbox and two lamps cast soft shadows by shadow maps; Lighting → Lamp Shadows, `--lamp-shadows` |
| [Ambient occlusion](ambient-occlusion.md) | Without ray tracing: the studio light darkened in gaps and under parts, estimated from the image at half size; Lighting → Ambient Occlusion, `--ambient-occlusion` |
| [Finishes](finishes.md) | Côtes de Genève, perlage and circular graining as grooves that stretch reflections, worked out per pixel; Movement → Finishes and `--finishes` |
| [Blued steel](blued-steel.md) | Screws, hands and hairspring as steel under a thin oxide film, its color shifting with angle (thin-film interference); Movement → Finishes → Blued Steel, `--finishes bluing` |
| [Ruby jewels](ruby.md) | Clear ruby when ray-traced: light bent into the jewels, absorbed and reflected inside, and a red fluorescent glow; the color matched to Panerai jewels |
| [GPU failures](gpu-failures.md) | When the GPU fails a frame: the error names the pass, a still or video frame is drawn again, a window starts its history afresh; Metal validation, the soak script and the lock between projects' GPU test runs |
| [Frame](frame.md) | The main plate and bridges as slabs of measured shapes, traced by marching squares; Movement → Frame and `--frame` |

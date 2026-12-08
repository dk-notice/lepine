# Lepine

A Mac app that shows an open pocket-watch movement in brass, steel and ruby, rendered in real
time. Every wheel turns at its true speed, the balance beats 21,600 times an hour, and the hands
show the actual time. Drag to turn the watch over: the dial on one side, the going train and
escapement on the other.

![The back of the movement at 10:08:30, ray-traced](docs/images/readme-back.png)

The movement follows the ETA 6497-2, a classic hand-wound pocket-watch caliber in the Lépine
layout: the small-seconds dial sits directly opposite the crown (in the hunter, or savonnette,
layout it sits at a right angle to it). Every part is generated from code; no CAD files are
included.

![The dial side at 10:08:30, with the open chapter ring showing the motion works](docs/images/readme-dial.png)

**Version 1.1.** What it shows:

- **The going train** (barrel, center, third, fourth and escape wheels with their pinions), each
  turning at its true rate with the clock, stepping 6 times a second.
- **The escapement and balance:** the balance swinging with a breathing hairspring, its impulse
  pin flicking the pallet fork, which lets the escape wheel forward half a tooth at each beat.
  The Time menu slows it down (1/10, 1/100, 1/1000) to watch, speeds it up (×10, ×60, ×3600)
  to see the hands and slow wheels turn, or pauses it; ⌘] and ⌘[ step faster and slower.
- **The dial side:** the motion works, three blued hands showing local time, and a white dial
  with Roman numerals: an open chapter ring, a full dial or none (Movement → Dial).
- **The frame:** the main plate and bridges with their ruby jewels, the balance's shock
  settings and the screws, the winding wheels and click, and the hairspring's stud and
  regulator. Movement → Frame hides them to show the bare train.
- **Materials:** gilt wheels, rhodium-plated bridges, steel, ruby and white enamel, with the
  machined finishes of a decorated movement (Côtes de Genève stripes on the bridges, perlage on
  the plate, circular graining on the wheels) and blued steel whose blue shifts with the viewing
  angle (Movement → Finishes).
- **Light:** a photographed studio, ray-traced in the window and in still frames, so parts
  reflect and shadow each other and the ruby jewels are clear and glow red (Lighting → Ray Tracing:
  Shadows, or Shadows and Reflections; Lighting → Denoiser). The studio's two bright lamps cast
  shadows that fall away from them (Lighting → Lamp Shadows; off saves about 2 ms a frame full
  screen). With ray tracing off, which takes about half the GPU time, the softbox and the lamps
  still cast soft shadows (Lighting → Lamp Shadows) and ambient occlusion darkens the gaps (Lighting →
  Ambient Occlusion). Lighting → Moving Light turns the studio slowly round the movement, so the
  highlights travel across the polished parts. Edges are antialiased (Image →
  Antialiasing), and Image → Depth of Field blurs what is nearer or farther than the movement's
  center (or the point panned to), as a macro lens does.
- **Navigation:** drag to turn it, shift-drag or right-drag to move it across the window, scroll
  or pinch to zoom, View → Reset View (⌘0) to start again; View → Enter Full Screen. Performance →
  Frame Rate draws 120, 60 or 30 frames a second. Performance → Ray Tracing Paths → Fill the GPU (the
  default) traces as many paths a pixel in each frame as the GPU has time for, so a lower frame
  rate or a smaller window gives a cleaner picture; One a Frame traces one, for less power. Performance
  → Resolution Scaling → Dynamic (the default) traces a smaller picture for MetalFX to enlarge
  only when the frame rate falls well short (under 75% of it); Off, 50% and 33% are fixed. View
  → Show Statistics shows frames per second, the GPU's time a frame, how busy the GPU is with its
  clock and watts, the GPU memory and CPU Lepine uses, and the paths traced. Lepine → About Lepine
  shows the version and credits.
- **Movies:** File → Export Video… (⌘E) writes an H.264, HEVC or ProRes movie from the window's
  view: its length, frame rate, size, speed and camera turns chosen in a sheet that estimates the
  time and file size, with progress and Cancel while it writes.

![The going train with the frame hidden (Movement → Frame off)](docs/images/readme-train.png)

Known limits are listed on each feature's page ([Features](docs/features/README.md)); later
plans are in the [build plan](docs/plan.md).

## Where it started

Lepine began with glclock, a small OpenGL demo by Masaki Kawase (last updated in 2000) that
shows a pocket watch: a case with a hinged lid, a dial and hands showing the time, and
environment-mapped reflections. Lepine's author found it
on the internet in the late 1990s (the Windows release, 4.42) and used to play with it. glclock is
still packaged in FreeBSD's ports collection as
[`x11-clocks/glclock`](https://freshports.org/x11-clocks/glclock/).

glclock shows the watch from the outside; Lepine opens it up and shows the movement inside.

<table>
<tr><th>glclock 6.0 beta 6 (2000)</th><th>Lepine 1.0 (2026)</th></tr>
<tr>
<td><img src="docs/images/glclock-default.png" width="400" alt="glclock's default watch, lid open, on a blue background"></td>
<td><img src="docs/images/readme-dial.png" width="400" alt="Lepine's dial side at 10:08:30"></td>
</tr>
<tr>
<td><img src="docs/images/glclock-wood.png" width="400" alt="glclock's wood style"></td>
<td><img src="docs/images/readme-back.png" width="400" alt="Lepine's back, ray-traced"></td>
</tr>
</table>

The glclock pictures are from its 6.0 beta 6 source built for macOS against macOS's OpenGL and
GLUT, captured from a 500 × 500 window and cropped: the default style and the wood style
(`woodclock`).

## Requirements

- macOS 27 or later on an Apple-silicon Mac with an M3 or later (hardware ray tracing)
- To build it: Xcode 27 or later, with its Metal toolchain

## Download

Each release on the [Releases page](https://github.com/dk-notice/lepine/releases) has
`Lepine-<tag>.zip` (as `Lepine-v1.0.zip`): a ready-built `Lepine.app`, signed and notarized by Apple, so it opens on
any Mac that meets the requirements. Unzip it and move `Lepine.app` to `/Applications`.

## Build and run

To make an ordinary Mac app, `build/Lepine.app` (with its icon and its own Dock entry), from the
repository folder:

```
scripts/make-app.sh
open build/Lepine.app
```

It can be copied to `/Applications`. It is signed for this Mac only ("ad hoc"), so it isn't
meant to be passed to other Macs: the downloadable releases are made with
`scripts/make-release.sh` ([howto](docs/howto.md#releasing-a-version)).

Or run it straight from the source, which also gives the `--render` command for still frames and
`--video` for movies:

```
swift run Lepine                                  # open the window
swift run Lepine --render frame.png               # write one 1280x800 frame to a PNG
swift run Lepine --render frame.png --size 640x400
swift run Lepine --render frame.png --time 10:08:30     # at a chosen time of day
swift run Lepine --render frame.png --view dial         # from the dial side
swift run Lepine --render frame.png --dial full         # dial: ring (default), full or none
swift run Lepine --render frame.png --frame off         # without the plates, bridges, jewels and screws
swift run Lepine --render frame.png --ray-tracing off   # without ray tracing (Lighting → Ray Tracing off)
swift run Lepine --render frame.png --ray-tracing off --ambient-occlusion off  # no ambient occlusion (add --lamp-shadows off for the plain studio light)
swift run Lepine --render frame.png --ray-tracing window  # as the window draws it with one path a pixel
swift run Lepine --render frame.png --reflections off   # ray-traced shadows alone (Lighting → Ray Tracing → Shadows)
swift run Lepine --render frame.png --lamp-shadows off  # without the lamps' shadows (Lighting → Lamp Shadows off)
swift run Lepine --render frame.png --light-turn 90     # the studio turned 90° (Lighting → Moving Light)
swift run Lepine --render frame.png --finishes none      # plain plates, bridges and wheels, unblued steel
swift run Lepine --render frame.png --antialiasing off   # jagged edges, for comparison
swift run Lepine --render frame.png --depth-of-field f/8 # blur what is out of focus: off, f/16, f/8 or f/4
swift run Lepine --video clip.mp4                       # a 10 s 1920x1080 movie from now
swift run Lepine --video clip.mp4 --speed 1/10 --orbit 1  # slow motion, the camera going once round
swift run Lepine --control                              # take text commands over a local socket
```

`--video` takes `--render`'s options for every frame, plus `--duration`, `--fps`, `--codec
h264|hevc|prores`, `--speed` and `--orbit`. In the app, File → Export Video… (⌘E) makes the same
movies from the window's view, with an estimate of the time and file size
([Video export](docs/features/video-export.md)).

`--control` lets scripts drive the running window: set View options, move the camera, read the
frame rate and each GPU pass's time, save screenshots, record frames and measure how fast the
picture settles ([Control channel](docs/features/control-channel.md)).

The first run builds the app, which takes a minute. See
[App window and offscreen render](docs/features/app-and-render.md).

Tests: `scripts/test.sh` (see [Testing](docs/testing.md)).

## Documentation

- [Features](docs/features/README.md): one page per feature
- [How it works](docs/how-it-works.md): terms and how the code is laid out
- [Testing](docs/testing.md): what is tested and what isn't
- [Assets](ASSETS.md): outside sources and their licenses

## Credits

- Movement layout and dimensions measured from Steen Winther's ETA 6497-1 model on GrabCAD, and
  a second ETA 6497 model on GrabCAD ([ASSETS.md](ASSETS.md)).
- Motion-works tooth counts measured from the same GrabCAD model and confirmed by a
  [diagram on Watch Repair Talk](https://www.watchrepairtalk.com/topic/29282-diagram-for-6497-motion-works/).
- Gear-train tooth counts from horology-student.org's page on the
  [Unitas/ETA 6497](http://horology-student.org/movements/modern-eta-and-clones/unitas-eta-6497-6498/).
- Studio lighting: "Studio Small 09" by Sergej Majboroda,
  [Poly Haven](https://polyhaven.com/a/studio_small_09), CC0. Materials follow Google's
  [Filament](https://google.github.io/filament/Filament.md.html) documentation.
- The statistics' GPU watts and clock are read the way
  [macmon](https://github.com/vladkens/macmon) (MIT) reads them; no code copied.
- Inspired by glclock by Masaki Kawase ("Where it started" above; its screenshots are used as
  its license allows, [ASSETS.md](ASSETS.md)) and by Bartosz Ciechanowski's
  [Mechanical Watch](https://ciechanow.ski/mechanical-watch/) article.

## License

MIT. See [LICENSE](LICENSE).

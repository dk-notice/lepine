# Lepine

A Mac app, being built, that shows an open pocket-watch movement in brass, steel and ruby,
rendered in real time. The goal: every wheel turns at its true speed, the balance beats 21,600
times an hour, and the hands show the actual time. Drag to turn the watch over: the dial on one
side, the going train and escapement on the other.

The movement follows the ETA 6497-2, a classic hand-wound pocket-watch caliber in the Lépine
layout: the small-seconds dial sits directly opposite the crown (in the hunter, or savonnette,
layout it sits at a right angle to it).
Every part is generated from code; no CAD files are included.

**Status:** early. The app shows the going train (barrel, center, third, fourth and escape
wheels with their pinions), each turning at its true rate with the clock; the balance swinging
with a breathing hairspring, its impulse pin flicking the pallet fork, which lets the escape
wheel forward half a tooth 6 times a second; on the dial side the motion works, three hands
showing local time and a white dial with Roman numerals: an open chapter ring, a full dial or
none (View → Dial); the main plate and bridges with their ruby jewels, the balance's shock
settings and the screws, the winding wheels and click, and the hairspring's stud and regulator,
which View → Frame hides to show the bare train.
Drag to turn it, scroll or pinch to zoom; View → Speed slows it to 1/10 or 1/100 to watch the
escapement. The parts are drawn in physically based materials (gilt wheels, silver bridges,
steel, ruby, white enamel), with the machined finishes of a decorated movement (Côtes de Genève
stripes on the bridges, perlage on the plate, circular graining on the wheels) and blued steel
screws, hands and hairspring whose blue shifts with the viewing angle (View → Finishes),
lit by a photographed studio and ray-traced, in the window and in
still frames, so the parts reflect and shadow each other and the ruby jewels are clear and glow
red (View → Ray Tracing and View → Denoiser).
With ray tracing off, which takes about half the GPU time, ambient occlusion still darkens
the gaps and the plate under the parts (View → Ambient Occlusion). View → Show Statistics shows
frames per second and the GPU's time a frame in a corner of the window. Edges are antialiased in
the window and in still frames (View → Antialiasing), and View → Depth of Field blurs what is
nearer or farther than the movement's center, as a macro lens does. Progress is tracked in the [build plan](docs/plan.md).

## Requirements

- macOS 27 or later on an Apple-silicon Mac with an M3 or later (hardware ray tracing)
- Xcode 27 or later, with its Metal toolchain

## Build and run

From the repository folder:

```
swift run Lepine                                  # open the window
swift run Lepine --render frame.png               # write one 1280x800 frame to a PNG
swift run Lepine --render frame.png --size 640x400
swift run Lepine --render frame.png --time 10:08:30     # at a chosen time of day
swift run Lepine --render frame.png --view dial         # from the dial side
swift run Lepine --render frame.png --dial full         # dial: ring (default), full or none
swift run Lepine --render frame.png --frame off         # without the plates, bridges, jewels and screws
swift run Lepine --render frame.png --ray-tracing off   # without ray tracing (View → Ray Tracing off)
swift run Lepine --render frame.png --ray-tracing off --ambient-occlusion off  # the plain studio light
swift run Lepine --render frame.png --ray-tracing window  # as the window draws it
swift run Lepine --render frame.png --finishes none      # plain plates, bridges and wheels, unblued steel
swift run Lepine --render frame.png --antialiasing off   # jagged edges, for comparison
swift run Lepine --render frame.png --depth-of-field f/8 # blur what is out of focus: off, f/16, f/8 or f/4
```

The first run builds the app, which takes a minute. To have an ordinary Mac app instead
(`build/Lepine.app`, with its own Dock icon), run `scripts/make-app.sh`, then
`open build/Lepine.app`. See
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
- Inspired by glclock and by Bartosz Ciechanowski's
  [Mechanical Watch](https://ciechanow.ski/mechanical-watch/) article.

## License

MIT. See [LICENSE](LICENSE).

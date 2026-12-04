# Lepine

A Mac app, being built, that shows an open pocket-watch movement in brass, steel and ruby,
rendered in real time. The goal: every wheel turns at its true speed, the balance beats 18,000
times an hour, and the hands show the actual time. Drag to turn the watch over: the dial on one
side, the going train and escapement on the other.

The movement follows the ETA 6497, a classic hand-wound pocket-watch caliber in the Lépine
layout: the small-seconds dial sits directly opposite the crown (in the hunter, or savonnette,
layout it sits at a right angle to it).
Every part is generated from code; no CAD files are included.

**Status:** nothing to run yet. Progress is tracked in the [build plan](docs/plan.md).

## Requirements

- macOS 27 or later on an Apple-silicon Mac (Metal 4 needs an M1 or later)
- Xcode 27 or later, with its Metal toolchain

## Build and run

Not yet: step 1 of the [build plan](docs/plan.md) adds the app and the commands to build and run
it.

Tests: `scripts/test.sh` (see [Testing](docs/testing.md)).

## Documentation

- [Features](docs/features/README.md): one page per feature
- [How it works](docs/how-it-works.md): terms and how the code is laid out
- [Testing](docs/testing.md): what is tested and what isn't
- [Assets](ASSETS.md): outside sources and their licenses

## Credits

- Movement layout and dimensions measured from Steen Winther's ETA 6497-1 model on GrabCAD, and
  a second ETA 6497 model on GrabCAD ([ASSETS.md](ASSETS.md)).
- Inspired by glclock and by Bartosz Ciechanowski's
  [Mechanical Watch](https://ciechanow.ski/mechanical-watch/) article.

## License

MIT. See [LICENSE](LICENSE).

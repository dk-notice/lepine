# Calibres

## What it does

A **calibre** is one movement design, such as the ETA 6497. The app is built so it can show
several (owner, 2026-12-05): each is a `Calibre` value holding that movement's numbers, and one
set of shared rules moves any of them. Today there is one, `Calibre.eta6497`; a second (the
ETA 6498) and a Movement menu wait until the 6497 and the app are complete (`docs/ideas.md`).

Nothing about this is visible: the 6497 looks and moves exactly as it did before calibres
existed.

## How to use it

```swift
let calibre = Calibre.eta6497
let pose = calibre.pose(at: WatchTime(secondsSinceMidnight: 36_510))  // every arbor's angle
calibre.transform(of: calibre.parts[0], in: pose)    // where that part is, as a 4×4 matrix
calibre.train.beatsPerTurn(of: .center)              // 21,600: once an hour
calibre.escapement.forkAngle(at: time)               // the lever's direction
Hand.minute.angle(at: time, in: calibre)             // clockwise from 12, seen from the dial
```

The app draws whichever calibre `MovementScene(renderer:calibre:)` is given (the 6497 by
default). The older names (`Watch.parts`, `GoingTrain.angle(of:at:)`, `Escapement.trainBeats(at:)`,
`Hairspring.centerline(balanceAngle:)`, …) still work and always mean the 6497; new code takes a
`Calibre`.

## How it works

**What a calibre holds** (`Sources/Movement/Calibre.swift`): its name; its arbors (`Arbor` is a
name, so each calibre lists its own; a related calibre can reuse the 6497's names for the same parts); its
gear train; its escapement; its hairspring layout; every moving part (`TrainPart`, each on one
arbor); every fixed part (`FramePart`, the main plate first); its tree of frames; which frames
carry the hairspring and the dial; the dial's angle; and the subdial's center.

**The shared rules** take a calibre's numbers as data:

- `GearTrain`: from the meshings and axes, each geared arbor's beats per turn, direction and
  phase (the angle at which meshing teeth interlock), and its angle after any number of beats.
  The minute-hand arbor is at phase 0 and turns clockwise seen from the dial; each mesh reverses
  the direction. The old code listed the directions by hand; they are now worked out the same
  way for any train.
- `LeverEscapement`: the balance's swing, the lift, the fork driven by the impulse pin, and the
  escape wheel's search against the stones (`docs/features/escapement.md`).
- `HairspringLayout`: the spiral's centerline for a balance angle and the 61 shapes made in
  advance (`docs/features/balance.md`).

**The tree of frames** (`Placement`). Each part is placed relative to a frame, and each frame
relative to its parent. The root is the main plate's frame. Each arbor has a frame on its axis
that turns with it about its own Z axis; a frame can also be tilted in its parent. For the 6497
every arbor's frame sits on the plate, and two fixed frames carry the hairspring (where the
balance is, not turning with it) and the dial (turned by the dial's angle, 0 here). A tourbillon
would add a cage frame turning with its arbor, with the escapement's arbors placed in it;
multi-axis tourbillons nest tilted cages. No tourbillon is built.

**The 6497's numbers stay where they were**: `GoingTrain`, `MotionWorks`, `Escapement`,
`PalletFork`, `Balance`, `Hairspring`, `Hand`, `Frame`, `Dial`. `ETA6497.swift` puts them
together. The train, escapement and hairspring are built first, apart from the calibre, because
the parts' own numbers use them (the escape wheel's mounting needs the train's phases; the
jewels and bridges need the axes).

**Checks when a calibre is built.** `Calibre.init` stops with a message if two frames share a
name; a frame other than the first has no parent, or the first has one; a frame's parent is
missing or comes after it; two frames turn with one arbor; the hairspring or dial frame doesn't
exist; an arbor has no frame, or its frame is off its axis (or not at height 0); an arbor is
neither geared nor the fork or balance; a part is on an arbor the calibre doesn't list; the
hairspring's frame isn't with the balance's, or its shapes span another swing than the
balance's; the dial's frame and the hands aren't turned by
the dial's angle; or a clear ruby frame part is stacked from more than one slab instead of turned
(`FramePart.Turning`).

**Drawing.** `MovementScene` places each part through its arbor's frame. Movement works in double
precision. The App takes the parent frames from Movement and does the part's own turn in single
precision, the way parts were placed before the tree, so the pictures are identical to the last
pixel.

## Files

- `Sources/Movement/Calibre.swift`, `ETA6497.swift`, `Placement.swift`, `GearTrain.swift`,
  `LeverEscapement.swift`, `HairspringLayout.swift`, `Arbor.swift`; the 6497's numbers in
  `GoingTrain.swift`, `MotionWorks.swift`, `Escapement.swift`, `PalletFork.swift`,
  `Balance.swift`, `Hairspring.swift`, `Hand.swift`, `Dial.swift`, `Frame.swift` (with the
  frame's parts in `MainPlate.swift`, `Bridges.swift`, `Jewels.swift`, `ShockSettings.swift`,
  `WindingWorks.swift`, `Regulator.swift`, `Screws.swift`); the older names in
  `Watch.swift` and as forwarders in `GoingTrain.swift`, `Escapement.swift`, `Hairspring.swift`,
  `Balance.swift`, `Hand.swift`, `Arbor.swift` (`allCases`) and Geometry's
  `HairspringShape.swift` (`mesh(balanceAngle:)`)
- `Sources/LepineApp/MovementScene.swift` (draws a calibre through its frames)
- `Sources/Geometry/DialShape.swift` (the subdial's center), `HairspringShape.swift` (a layout)
- `Tests/MovementTests/CalibreTests.swift`, `Tests/AppTests/MovementSceneTests.swift`

## How it was checked

- `MovementSceneTests.everyPartIsDrawnWhereTheCalibrePlacesIt`: every part the App draws sits
  where `Calibre.transform` puts it, within 1e-4 (step 12-1).
- `CalibreTests`:
  - Every part of the 6497 sits on its arbor's axis at its mid-height, turned by its arbor's
    angle plus its mounting angle, at five times including during a beat and just before
    midnight.
  - The pose is the escapement's and the train's, arbor by arbor.
  - Every arbor has a frame turning with it; the arbors are the geared ones plus the fork and
    balance.
  - A balance placed in the center arbor's frame (standing in for a tourbillon cage) is carried
    round with the center arbor and still turns with the balance.
  - A frame tilted a quarter turn about X turns about its own Z axis.
- Every test from before calibres passes unchanged, the reference images included.
- 31 renders (10:08:30, 10:08:30.163 during a beat, 03:41:07.497, 23:59:59.995 and midnight; dial,
  back and back-flat views; frame on and off; plus the full dial) were byte-identical before and
  after (one-off, step 6d).
- A dump of every part, meshing, axis, phase, beats per turn, direction, hairspring shape and
  the pose at 1,700 moments was identical to the last digit before and after (one-off, step 6d).
- Placing parts in double precision all the way changed edge pixels in 10 of the 31 renders
  (frame off); hence the single-precision last step (one-off, step 6d).
- Applying the tilt after the turn instead of before failed
  `tiltedFrameTurnsAboutItsOwnAxis` (planted fault, one-off, step 6d).

## Not checked

- A second calibre: nothing yet tests that the shared rules work for another layout.
- The frame tree with a frame that turns inside another turning frame and carries gears: the
  gear train and escapement still work in their parent's frame, which is the plate for every
  arbor of the 6497; a tourbillon would need rules for gears whose frame turns.

## Known limits

- The tests still go through the 6497's older names; moving them to run against each calibre
  comes with a second calibre (`docs/ideas.md`).
- `Arbor.allCases` lists only the 6497's arbors.
- `Hand.arbor` names the 6497's arbors (center, hour wheel, fourth); a calibre that names them
  differently would need that to become data.
- The dial's printing is the same for every calibre; only the subdial's center and the dial's
  angle can differ.

## Decisions

- Several movements in one app, picked from a menu, each a calibre sharing one engine (owner,
  2026-12-05; changed the fixed architecture).
- The 6497's numbers stay in their files; only the rules moved into `GearTrain`,
  `LeverEscapement` and `HairspringLayout`, with the older names forwarding to the 6497, so every
  test passed unchanged (step 6d).
- Placement is a tree of frames, not a flat "arbor axis + angle", so a tourbillon can come later
  without changing Geometry or the Renderer (owner's brief, step 6d).
- The App does a part's own turn in single precision, as before the tree; in double the renders
  were not byte-identical (step 6d).
- "Calibre", the watch trade's word, in text and identifiers, and for a future `--calibre`
  option (owner, 2026-12-05).

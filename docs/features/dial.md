# Dial

## What it does

Puts a dial between the motion works and the hands, in one of three styles:

- **Ring** (the default): a chapter ring, the outer band carrying the numerals, with the middle
  cut away so the motion works and the train show through; the small-seconds subdial is a small
  ring of its own, joined to it.
- **Full**: a solid dial with holes only for the hands' pipes and the fourth arbor.
- **None**: no dial.

The printing is the same in both: Roman hour numerals standing radially, "IIII" for four and
none at 6, where the subdial sits; a railway minute track (two thin circles with a tick for
every minute, wider at each hour); and a subdial with a tick for every second and the numbers
10 to 60. The dial is white and the printing near black, flat colors until step 7a.

![The ring dial at 10:08:30](../images/dial-ring.png)

## How to use it

In the window: **View → Dial → Ring (Open Center), Full or None.** The choice applies to every
window and is kept for the next launch.

```
.build/release/Lepine --render dial.png --view dial --time 10:08:30              # ring
.build/release/Lepine --render dial.png --view dial --time 10:08:30 --dial full
.build/release/Lepine --render dial.png --view dial --dial none
```

`--dial` defaults to `ring`, whatever the window's setting.

```swift
import Geometry
import Movement

Dial.Style.allCases                      // [.ring, .full, .none]
DialShape.plateOutline(for: .full)       // Outline? (nil for .none), world XY, mm
DialShape.printingOutlines()             // every tick, line and glyph piece
Lettering.outlines(of: "XII", capHeight: 2.2)
```

## How it works

**Layout** (`Dial`, Movement). Every size is chosen, not measured: the CAD model has no dial.
It is laid out round the hands as they are. The minute hand's tip (16 mm) ends mid-track and the
seconds hand's (3.6 mm) on the subdial's ticks.

| Piece | Size (mm) |
|---|---|
| Plate | radius 18.3 (the movement's Ø 36.6), z −2.80 (front) … −2.45 |
| Printing | 0.03 thick on the front, z −2.83 … −2.80 |
| Full dial's holes | center 1.05 (hour wheel pipe 0.95); fourth arbor 0.45 (arbor 0.28) |
| Chapter ring | inner radius 12.6 |
| Subdial | center (0, −10.25) on the fourth arbor; ring 2.2 … 3.9 |
| Minute track | circles at 15.5 and 16.5, lines 0.08 wide; ticks 0.08, hour ticks 0.22 |
| Hour numerals | cap height 2.2, foot at radius 12.95 |
| Subdial printing | track at 3.75; ticks from 3.35, every fifth from 3.05; numerals 0.5 tall at radius 2.62 |

The dial fits between the motion works (lowest face −2.3) and the seconds hand (its face
nearest the dial at −2.97). It is fixed to the plate, so it has no arbor; the app draws it in the calibre's dial frame,
turned by its dial angle (0 for the 6497: [calibres.md](calibres.md)).

**Seen from the dial, +X runs to the left.** The printing is laid out as a reader sees it
(`u` right, `v` up towards 12), then mirrored into world coordinates (`Dial.worldPoint`: x = −u).
A mirror reverses every loop, so `DialShape.oriented` sets the outer boundary back to
counterclockwise and the holes to clockwise.

**Plate** (`DialShape.plateOutline`). The full dial is a disc with two round holes. The ring
dial's open middle is one hole: the chapter ring's inner circle, less the subdial's rim where it
reaches in. Its loop runs along the inner circle from one crossing with the subdial, the long way
over 12, to the other, then back over the top of the subdial's rim. The subdial's own opening is
a second hole.

**Printing** (`DialShape.printingOutlines`). Ticks are thin rectangles and track lines are thin
rings. Each numeral comes from `Lettering`, which sets the text in Times New Roman (shipped with
macOS) through Core Text. It flattens each glyph's curves into 8 straight segments per curve and
sorts the contours into outer boundaries and holes by nesting: inside an odd number of others
means a hole. Hour numerals are turned so their "up" points away from the center; subdial
numerals stand upright. Every piece is extruded and joined into one mesh (`Mesh.append`).

**Lighting.** The key light shines on the back. The dial side gets its mirror image (z flipped
in `Shaders.metal`), so the white dial isn't lit by the fill alone.

## Files

- `Sources/Movement/Dial.swift`
- `Sources/Geometry/DialShape.swift`, `Lettering.swift`; `Mesh.append` in `Mesh.swift`
- `Sources/LepineApp/MovementScene.swift` (drawing), `LepineApp.swift` (View → Dial),
  `MovementView.swift`, `RenderCommand.swift` (`--dial`)
- `Tests/GeometryTests/DialShapeTests.swift`, `LetteringTests.swift`;
  `Tests/AppTests/ReferenceImageTests.swift` with `Tests/AppTests/References/`,
  `Tests/AppTests/RenderCommandTests.swift`

## How it was checked

- `DialShapeTests`:
  - The ring and full plates are closed meshes holding their outline's area × thickness; no dial
    has no plate.
  - Every printing piece is a closed solid with no zero-area triangles.
  - Every part reaching the dial's heights clears a hole by at least 0.02 mm in both styles, and
    those parts are exactly the cannon pinion pipe, the center arbor's dial end, the hour wheel
    pipe and the fourth arbor.
  - All printing sits on the plate in both styles.
  - XII is towards the crown, III on the right and IX on the left seen from the dial; "XI" reads
    X then I.
- `LetteringTests`: the font is installed; a capital stands at the asked height on the baseline;
  text is centered; "10" and "8" have their holes.
- `ReferenceImageTests`: the scene at 10:08:30, 640×400, from the dial side in each style and
  from the back, matches its stored image ([testing](../testing.md)).
- `RenderCommandTests`: `--dial` takes each style, defaults to the ring, and refuses an unknown
  or missing value.
- Un-mirroring the dial (`worldPoint` returning (u, v)) failed both numeral tests and the dial-side
  reference images. Moving the numerals out 0.25 mm failed the ring and full reference images
  (one-off, step 4b).
- Dial-side renders at 10:08:30 (each style) and 12:00:00 (full) were looked at and read right.
  A window capture showed the ring dial from the back with nothing in the log (one-off, step 4b).
- View → Dial switched between the three styles, and the choice was still set after quitting and
  relaunching, tried by hand (one-off, step 4b).

## Not checked

- The reference images are this machine's (M4 Max). Another GPU may differ by more than the
  tolerance.
- Glyph outlines at other fonts: `Lettering.group` assumes contours nest and never overlap, true
  of Times New Roman.

## Known limits

- Every dial size is chosen; nothing is measured from a real 6497 dial.
- If Times New Roman were missing, Core Text would substitute another font without a word;
  `LetteringTests.timesNewRomanIsInstalled` would fail.
- The dial's back is drawn the same white as its front. From the back, a white ring shows round
  the train until the main plate covers it (step 6).
- The printing is raised 0.03 mm geometry, not a texture. Its edges are jagged until
  antialiasing (step 7d).
- No see-through (glass) dial: it needs transparency, which belongs with the materials in step 7.

## Decisions

- **Three styles, ring by default:** the owner didn't want an opaque dial hiding the motion
  works (owner, 2026-12-04; step 4b). A see-through dial waits for transparency (step 7).
- **The look:** white with black Roman numerals, IIII, no VI, a railway minute track, and a
  subdial numbered 10–60 (owner, 2026-12-04; step 4b). Other looks stay in `docs/ideas.md`.
- **Switched by View → Dial and `--dial`,** kept in the app's user defaults, until a settings
  window exists (`docs/ideas.md`) (owner, 2026-12-04; step 4b).
- **Printing as thin geometry from glyph outlines,** not a texture: it reuses the outline,
  triangulation and extrusion code, and needs no texture coordinates or samplers in the
  renderer yet (step 4b).
- **A mirrored key light on the dial side:** with the one light on the back's side, the white dial
  came out mid gray (step 4b). Real lighting replaces both in step 7a.
- **The chapter ring and subdial as one outline,** so their overlap isn't two coplanar faces
  fighting for the same pixels (step 4b).

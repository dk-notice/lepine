# Build plan

What gets built, in order. Each step ends with something the owner can see or try (or a measured
result), committed. Finished steps are listed in the table below. How each feature works now, how
it was checked and why it is built that way (its "Decisions") is on its page in
`docs/features/`; the detail of a step is in its merge commit (`git log --grep "^Step 7:"`).

**Status:** Part 1; step 2 is next.

## Finished steps

| Step | What it built |
|---|---|
| 0 | Project set up from the template: architecture, test script, Part 1 plan, asset sources |
| 1 | Skeleton: Swift package with four modules, Metal 4 window, `--render` to PNG, watch time |

## Batch-end checks

One line per check: when, what it covered, how many points came back and where each went.

# Part 1 — a first working version

An open ETA 6497-style movement that keeps real time, viewed from any angle. Part 1 is done when
the list under "Part 1 is done when" in `state.md` is met; then tag `v1.0`.

Measurements come from the GrabCAD models in `reference/` (see `ASSETS.md`); each step that needs
a number measures it there and notes the source in the code.

### 1 — Skeleton

The Swift package with its four modules (`CLAUDE.md`, "Architecture"), a window that opens and
draws a plain background with Metal 4, and `--render <file.png>` that writes one frame to a file
without opening a window. Result: the app opens a window. Tests: one Movement test passes
through `scripts/test.sh`; a Renderer test renders offscreen and checks the image size; running
`--render` writes a PNG.

### 2 — One gear

Procedural wheel geometry: a toothed rim with a real tooth profile, arbor hole, spokes, given a
tooth count and module (tooth size). One wheel drawn shaded and turning. Result: a single
gear spinning. Tests: mesh has no gaps or bad values, tooth count matches, pitch radius matches
module × teeth / 2.

### 3 — Going train

The going train (barrel, center wheel, third wheel, fourth wheel, escape wheel, and their pinions)
at the positions and sizes measured from the GrabCAD model, each turning at its true speed from
the clock. Plain gray, no plates yet. Result: the whole train turning, the center wheel once
an hour, the fourth wheel once a minute. Tests: ratios give one turn per hour and per minute;
meshing wheels sit at the sum of their pitch radii apart; angles at chosen times.

### 4 — Dial side and hands

The motion works (cannon pinion, minute wheel, hour wheel: the 12:1 gearing for the hour hand),
dial, and hour, minute and small-seconds hands showing local time. Drag to orbit, scroll to zoom,
so the watch can be turned between dial and back. Result: the real time on the dial. Tests:
hand angles at chosen times including midnight, noon and a time-zone change; reference images of
the dial at 10:08:30.

### 5 — Escapement and balance

Pallet fork, balance wheel and hairspring. The escape wheel steps forward on each beat, 18,000
beats per hour (5 per second); the balance swings back and forth and the fork flicks between its
banking pins in step with it. Motion is scripted from the time, not simulated. Result: the
watch ticking. Tests: beats per second, the escape wheel's steps keep pace with the train, the
fork and escape wheel are never drawn overlapping (checked at many moments of one beat).

### 6 — Frame

Main plate, barrel bridge, train-wheel bridge, balance cock, pallet bridge, screws, jewels, and the
winding wheels (crown wheel, ratchet wheel) on the barrel bridge. Result: a complete
movement. Tests: every arbor (axle) passes through a jewel or bearing in each plate or bridge it
crosses; nothing overlaps (checked by bounding volumes).

### 7 — Materials and lighting

Physically based materials: gilt brass, polished and brushed steel, blued screws and hands, ruby
jewels, enamel dial. Image-based lighting (reflections from a surrounding environment), shadows,
antialiasing. Result: the watch looking like metal and stone, not plastic. Tests: reference
images at fixed times and angles.

### 8 — Polish and v1.0

Steady 120 frames per second on a ProMotion display, full-screen mode, an About window with
credits, README screenshots. Batch-end checks (`docs/howto.md`), then tag `v1.0`. Result: the
finished first version. Tests: frame-time check over a minute of running; all reference images
re-approved by the owner.

# Part 2 — improving a working version

How it works (keep this; adjust with the owner):
- **Batches:** work in themed batches of 3–5 steps, chosen with the owner from `docs/ideas.md`
  and written here before they're built. Finish a batch, the owner uses the result for a while,
  then re-read the next batch's outline with them and adjust it. Step numbers carry on from
  Part 1.
- **Step sizes:** features follow the usual step process (`CLAUDE.md`). Tiny tweaks (a default, a
  label, a range) collect in `docs/tweaks.md` and are done together in one housekeeping session.
  Bugs are listed in `docs/bugs.md`; each gets a short session of its own, with a test that would
  have caught it.
- **Cleanup:** every few steps, one session that only tidies (`/simplify` on one area at a time,
  no features), so the code stays easy for the next session.
- **Versions:** tag `main` at the end of each batch (`v1.1`, `v1.2`, …).
- **End of a batch:** before tagging, the batch-end checks in `docs/howto.md`. What each found is
  noted under "Batch-end checks" above.
- Start a step's session with `/next-step`.

Batches are chosen from the owner's wishes and `docs/ideas.md` (marked "Planned: step N" there;
the details stay in that file). The batches after the current one are outlines: before starting
each, re-read it with the owner after they've used the result, and adjust.

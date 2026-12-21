# Build plan

The work ahead, in order. Each step ends with something the owner can see or try (or a measured
result), committed. Finished steps are in [finished.md](finished.md). How each feature works now
and why it is built that way (its "Decisions") is on its page in `docs/features/`; the detail of
a step is in its merge commit (`git log --grep "^Step 7:"`).

**Status:** Part 1 (`v1.0`) and batch v1.1 (`v1.1`) are done; each version is released on GitHub
with a notarized app. Batch v1.2: every step but 17c is done; next 17c.

# Part 2 — improving a working version

How it works (keep this; adjust with the owner):
- **Batches:** work in themed batches of 3–5 steps, chosen with the owner from `docs/ideas.md`
  and written here before they're built. Finish a batch, the owner uses the result for a while,
  then re-read the next batch's outline with them and adjust it. Step numbers carry on from
  Part 1.
- **Kinds of session:** feature steps, bugs and a cleanup every few steps run through
  `/next-step` ("Kind of session"); tweaks and small bugs run through `/light-step`.
- **Versions:** tag `main` at the end of each batch (`v1.1`, `v1.2`, …).
- **End of a batch:** before tagging, the batch-end checks in `docs/howto.md`. What each found is
  noted under "Batch-end checks" in `docs/finished.md`, and the batch gets a row in its
  "Finished batches".
- Start a step's session with `/next-step`.

Batches are chosen from the owner's wishes and `docs/ideas.md` (a chosen idea moves here with its
details, and leaves that file). The batches after the current one are outlines: before starting
each, re-read it with the owner after they've used the result, and adjust.

## Part 2 order (owner, 2026-12-06)

Camera and performance first, because measuring makes every later rendering step checkable;
then light and shadow, the owner's open wish; then features that explain the movement, the watch
around it, choices of look, and only then a second movement (`CLAUDE.md`). Batches after v1.2 are
outlines: re-read with the owner before each.

### Batch v1.2 — Light and shadow

Steps 13a to 17b are done ([finished.md](finished.md)).

- **17c — Batch-end checks** (`docs/howto.md`), then tag and release `v1.2`.

### Later batches (outlines)

- **Seeing how it works:** stepping a beat at a time while paused (speeds and pause: step 13c); an escapement
  close-up with each phase named (needs the stepping), with click to focus; part labels on
  hover; exploded view; cutaway. The tick sound is small enough for a `/light-step`.
  - Exploded view (owner, 2026-12-09): model it on antikythera's step 19a
    (`dk-notice/antikythera`, `docs/features/exploded-view.md`, `ExplodedView.swift`): its
    controls (menu item easing apart over a second, slider, control-channel `explode`,
    `--explode 1` for stills and `0:1` for movies) and its tests, above all "no part passes
    another" (its open bug: the case stays while the Main Plate moves through it). Differently
    from it: the six named groups in `docs/ideas.md`, not layers found from depth (that gives
    every wheel its own layer), and no stretched parts (a watch's arbors are part of their
    wheels; jewels and screws go with their plate or bridge). Check the lighting first on a
    taller scene: shadow-map sharpness and smearing while parts move (guesses, not measured).
- **The watch itself:** case, crystal and crown with an opening case back (first: winding needs a
  crown); the mainspring running down; winding and hand-setting by the crown with the mechanism
  moving.
- **Make it yours:** more dial looks and the see-through dial; a settings window, last, gathering
  every option that exists by then; a screen saver.
- **More movements:** a cleanup first (tests off the 6497-only names, explicit roles for frame
  parts, the 6497 numbers out of `OrbitCamera`), then the ETA 6498 and the Movement menu. The
  2824-2 waits for the answers listed in `docs/ideas.md`.

Left parked: motion blur (it fights the antialiasing and accumulation, and slow motion makes it
moot).

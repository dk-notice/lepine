# Parked ideas

<!-- template:start intro -->
One line each, with what it relates to. Not part of the plan until promoted into `plan.md`
(`CLAUDE.md`, "How we work"). Bugs are in [bugs.md](bugs.md) and tiny changes in [tweaks.md](tweaks.md), not here.
An idea promoted into the plan moves there: its details (measurements, sources, the owner's
words) go into the step's section of `plan.md`, and its line here is deleted. "Not taken" and
"Not wanted" hold one line each: what, a few words why, and the decision's tag. Longer reasoning
worth keeping goes in the feature page's "Decisions".
<!-- template:end intro -->

## The watch

- A case, crystal and crown, with the case back opening to show the movement. glclock's hinged
  lid and reflective crystal are a reference for the look (`ASSETS.md`).
- A tick sound on each beat.
- Jewels with a true cone for the oil sink and a sloped chamfer instead of steps (step 12-2):
  the jewels are turned now (`FramePart.Turning`), but each ring is a rectangle in
  cross-section, so a slope needs sloped rings in `Turning`, `TurnedShape.crossSection` and the
  slabs the tests read; it changes how the ray-traced jewels look, so it waits for the owner's eye.
- The balance's swing shrinking as the mainspring runs down (running time: 53 hours,
  ETA's CT 6497-2; the -1's document gives 46 hours minimum), with a way to wind it.
- Motion blur on the fast parts (balance, escape wheel), as glclock does.
- Click to focus (step 7d-2): depth of field focuses on the orbit target only; a click on a part
  could set the focus to its depth (read back from the depth image), easing there over a fraction
  of a second as a camera's focus does.
- Ray tracing's matte shadows from the softbox are faint (found in step 13b-1, 2026-12-07): a
  blocked diffuse ray takes away the studio blurred to roughness 0.6, spreading the softbox over
  half the sky, so a post that hides the whole softbox from a matte floor darkens it 17 levels
  ray-traced against 104 with shadow maps (the softbox gives over half that floor's light). Only
  the dial and printing are matte. Ideas: read the unblurred studio along a blocked diffuse ray,
  or aim diffuse rays at the softbox as at the lamps (more grain: see below).
- Lamp shadows from the large softbox too (step 13a, 2026-12-07): at a lamp threshold of 10 or
  20 times the studio's mean the softbox is a lamp and its shadows fall away from it, but the
  window's grain after 32 frames doubled (6–12 levels from a clean still against 3–5). Worth
  trying again with more paths a pixel (extra paths only where history is short helped little,
  step 14b-1), or two aimed rays a path.
- Cheaper lamp shadows (step 13a, 2026-12-07): about 2 ms a frame full screen on an M4 Max, of
  which about 0.13 ms is the larger shader and the rest lamp look-ups and rays. Ideas: an alias
  table in place of the binary search; skipping the lamp work on surfaces facing away from both
  lamps.
- Turning the crown to wind the mainspring or set the hands, with the winding mechanism moving
  (the GrabCAD download includes diagrams of each stage).
- Exploded view (discussed with the owner, 2026-12-05): pull the parts apart in about six
  groups along the arbors (dial and hands, motion works, main plate, going train, bridges,
  balance and escapement), with a slider or animation between assembled and exploded, and the
  movement kept running so the train turns layer by layer. Moving along the arbors only keeps
  meshing gears lined up. Which group a part is in belongs in Movement; the App applies the
  spread. Needs a wider zoom range. Rejected: every part at its own height (a tall, unreadable
  stack). Later: an assembly animation in ETA's assembly order. Pairs with the labeled mode
  below; could make a Part 2 batch, "seeing how it works", with the slow-motion idea.
- Better slow motion (discussed with the owner, 2026-12-05): speeds from 1/1000 to ×3600 and
  pause were built in step 13c ([speed.md](features/speed.md)), as menu choices rather than a
  slider. Still to do: while paused, arrow keys to step a beat (1/6 s) forward or back, or a few
  ms through the lift. Rejected: slowing only during the lift (distorts the balance's swing).
  A timeline to drag overlaps with stepping. All of it is the App's clock; Movement still only
  takes a time.
- A labeled mode naming each part when hovered, as in Ciechanowski's article.
- A sunbeam through a window (owner, 2026-12-05): a narrow light with a hard shadow of its own,
  sweeping across the parts. Step 15 built the slow sweep by turning the whole studio
  ([moving-light.md](features/moving-light.md)); a sunbeam needs a new light in both lightings
  (aimed shadow rays and a shadow map) and its own place in the studio-only light.
- An escapement close-up mode (owner, 2026-12-05): a camera preset on the fork, paused and
  stepped (see the slow-motion idea), with each phase of a beat named on screen (unlocking,
  impulse, drop, lock).
- A cutaway (owner, 2026-12-05): a movable clipping plane slicing the plates and bridges, to
  show pivots in their jewels and pinions under the bridges. Uses the existing geometry.
- Customizing the watch through options (owner, 2026-12-04): a settings window for dial on/off
  and style, hand style, colors and finishes, perhaps saved presets. Grows more useful as parts
  are added; a step of its own.
- More dial looks, beside the white Roman one built in step 4b: cream enamel, silver or black;
  Arabic or Breguet-style numerals; a sunk small-seconds subdial. Could become a setting to
  switch between.
- A see-through (smoked sapphire) dial, the third option the owner raised for 4b: needs
  transparency, so after step 7's materials (owner, 2026-12-04).
- A second calibre, the ETA 6498 (hunter), and a Movement menu: was step 6e, moved here (owner,
  2026-12-05): no second movement until the 6497 and the app's features are complete. The menu
  switches calibres and remembers the choice, `--calibre` picks one for `--render`, and the 6498
  should need only data, not changes to the shared engine ([calibres.md](features/calibres.md)). What research found
  (2026-12-05):
  - The 6498 is not the 6497 with its dial turned. Its seconds is 90° from the crown (6497:
    opposite it), and it has its own main plate, barrel bridge, third and fourth wheels; the
    ratchet wheel, crown wheel and click sit elsewhere. Balance and escapement seem unchanged.
    Sources: [Caliber Corner](https://calibercorner.com/eta-unitas-caliber-6497-vs-6498/),
    [Monochrome Watches](https://monochrome-watches.com/history-eta-unitas-6497-and-6498-hand-wound-lepine-savonette-movements-technical-guide).
    No tooth counts or positions in either.
  - Measurements needed: GrabCAD lists an "ETA 6498-1 complete watch movement", seemingly by the
    6497 model's author, converted from it (to download into `reference/grabcad/`). ETA's
    CT 6498-2 ([PDF](https://patrimoine.bourgognefranchecomte.fr/documents/ETA_6498-2.pdf))
    for its parts list.
  - First, with no visible change: move the tests off the 6497's older names (`Watch`,
    `GoingTrain`, `Escapement`, `Hairspring`, `Balance.forkAngle`/`impulsePin`, `Hand.part`,
    `Arbor.allCases`, `HairspringShape.mesh(balanceAngle:)`) so each runs against every
    calibre, then drop the names nothing uses. `Hand.arbor` names the 6497's arbors.
- A third calibre, the ETA 2824-2 (or the compatible Sellita SW200-1), an automatic with a
  date and center seconds (owner's research, 2026-12-05: `reference/research/eta-2824-2-research.md`,
  not in git). Best after the 6498 (above), once two calibres have been used for a while. Open before planning:
  - Which going train is right: two sources disagree (20- or 15-tooth escape wheel, 108 or 96
    teeth on the seconds wheel). One close photo of a real movement's seconds wheel settles it,
    before any code.
  - Whether the rotor may swing with gravity when the watch is turned: the first exception to
    "every angle comes from the time" (owner's decision).
  - Where the layout comes from: no free, verified CAD model. Candidates: a $39 royalty-free
    STEP model (Free3D, zraven), scaled measurements from ETA's parts drawings, or a real
    movement under a loupe.
  - Engine change needed: under one of the two trains the barrel and intermediate wheel turn in
    fractional beats (37,329,600/221 and 369,600/13), which `GearTrain` refuses today; it would
    need exact fraction arithmetic. The rest (8 beats a second, a 50° lift, a third wheel
    driving two gears, two assemblies on the center axis) is data for the 6d engine.
  - No source yet for the motion works, winding or date-work counts beyond a few (cannon pinion
    16, date ring 31, ratchet wheel 63).
- Less grain around the escapement in the window's accumulated ray tracing (owner noticed,
  2026-12-05: the rest looks very clean). Investigated in step 14b-1 and parked (owner,
  2026-12-07): nothing tried made it look better. What was found, offscreen at 1600 × 1000 from
  the back, window frames (`--ray-tracing window`) against 256-sample stills at six moments:
  - **Measure flat areas only.** Most of the difference sits on the edges of moving parts
    (hairspring coils, balance rim, ruby), which swamps the grain. Leave out pixels within 2 of
    an edge (a neighbor more than 24 levels off) in either image, and compare with antialiasing
    off on both, so edges match. Today: 1.7% of the flat plate under the balance more than 10
    levels off, 0.17% of the rest.
  - **It is mostly smear, not grain.** The balance swings about 44° a frame at 120 Hz, so its
    shadows and reflections on the plate move a long way each frame; under it the error barely
    changes whether the mean holds 8, 32 or 128 frames, or 2 (slightly worse), while elsewhere
    it falls with more frames. A map of each pixel's history showed sweeping wedges of plate
    with 0 to a few frames.
  - **Extra paths where the history is short** (the tracer reading the accumulation's history):
    8 paths on a pixel's first frames, 4 while under 16 frames, or 2 while under 32 gave no
    visible change and at best 8.5 → 8.0 levels mean under the balance, for 2.6 → 3.2 to 4.6 ms
    a frame. Costly because a pixel tracing more holds up its whole group of 32 GPU threads, and
    with antialiasing on, edges everywhere qualify (below). Numbering the extra paths from 2³¹
    made them too light, not explained; numbering them on from the frame's own paths didn't.
  - **History clipping** (the history kept within the neighbors' mean ± 1 or 2 standard
    deviations, Salvi 2016): blotches under the balance 1.7% → 0.9%, elsewhere 0.17% → 0.4%,
    +0.2 ms; it cuts off rare real light such as lamp-shadow hits, and with antialiasing on it
    looked no cleaner.
  - **Left to try:** A-SVGF (Schied et al. 2018: re-trace a few pixels with last frame's random
    numbers to find where the light changed, and shorten the history only there). Likely to
    trade smear for grain under the balance rather than make it clean; a step of its own.
- Part paths with Performance → Ray Tracing Paths → Fill the GPU (step 12b, 2026-12-06): it adds whole
  paths a pixel only, so at 120 fps full screen, where one path takes 89–98% of the frame
  (7.43 to 8.19 of 8.33 ms), the remaining 0.1 to 0.9 ms goes unused. A second path on part of the pixels (a checkerboard, or
  where the history is short, as in the grain entry above, which cost more than it gained) would
  use it.
- Edge pixels lose their accumulated history every frame with antialiasing on (found in step
  14b-1, 2026-12-07): the camera's jitter moves their sample across the edge, so the history's
  depth no longer matches within 0.2% and they start again from the neighbors' blur, leaving the
  smoothing to the antialiasing. Seen on a map of history lengths along every edge of the
  movement; how much grain it leaves at edges is not measured.

## Working on the project

- A screen saver version of the app. Owner, 2026-12-06: not realistic while ray tracing runs the
  GPU this hard (it would drain a battery), not a big deal. If tried later: 30 fps (Performance → Frame
  Rate), fixed work a frame, ray tracing off.
- Hardening from the v1.0 fresh-eyes code review (2026-12-06), left for the cleanup before a
  second calibre (`plan.md`, "Later batches"; the rest was done in step 12-1): plates and
  bridges are told apart in the App (brass `FramePart` → rhodium with Côtes, the main plate the
  first by name; `metal:` defaults to brass): give frame parts an explicit role. The orbit
  target (z −1) and framing are 6497 numbers in `OrbitCamera`. Still matched by hand after 12-1:
  the shaders' texture and buffer indices, the G-buffer's order, and the depth of field's tile
  size (`tileSize` in `DepthOfField.metal`, copied into `DepthOfField.swift`); render tests
  catch only gross mismatches.

- Hardening from the v1.1 fresh-eyes code review (2026-12-06, step 12c), not done: Fill the
  GPU doesn't restart its half-second period after a gap in drawing (a covered window), so the
  first period after it mixes frames from before the gap with a GPU whose clock has slowed,
  which could cost one needless step down and a 30 s hold (low confidence: not seen; restart
  the period when its frames are more than a period apart, as `FrameStatistics` does).

## Not taken

Suggestions (from reviews, outside readers, earlier sessions) that were weighed and turned down,
each with the reason, so they aren't raised again without a new one.

- Weighting the accumulation's frames by their paths (step 14b, owner agreed 2026-12-07): Fill
  the GPU keeps the count steady, and with a steady count it gives exactly the same mean.
- A cheaper test for long averaging (step 14b-2, owner 2026-12-07: keep the exact one): it would
  miss second-order cases ([ray-tracing.md](features/ray-tracing.md), "Decisions").

## Not wanted

- A lighter mode on battery (owner, 2026-12-06): the app isn't used on battery; Performance →
  Frame Rate covers it by hand.
- Fixed quality presets (owner, 2026-12-06): Fill the GPU does that job
  ([performance.md](features/performance.md), "Decisions").

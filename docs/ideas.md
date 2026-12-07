# Parked ideas

<!-- template:start intro -->
One line each, with what it relates to. Not part of the plan until promoted into `plan.md`
(`CLAUDE.md`, "How we work"). Bugs are in [bugs.md](bugs.md) and tiny changes in [tweaks.md](tweaks.md), not here.
Ideas promoted into the plan are marked **Planned: step N**; built ideas are deleted from here
(the feature page says what was built).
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
- **Planned: step 13.** Real cast shadows (owner, 2026-12-05): the studio's brightest softbox treated as a lamp with a
  direction, so parts throw shadows on what lies below them. Without ray tracing: shadow mapping;
  with ray tracing: rays sampled towards that lamp. Ambient occlusion has no direction, so it
  casts no shadow; ray-traced shadows come from the whole studio, not one lamp, so they are soft.
  Zoomed in on the dial side, the dial ring over the center wheel throws a soft shadow ray-traced,
  none with ambient occlusion.
  Better shadows without ray tracing (owner, 2026-12-06: "the non-raytraced version could use
  some work"). Options, in the order recommended: (1) a shadows-only ray-tracing mode, tracing
  only the short shadow rays, perhaps at half resolution; it builds on what exists, and might
  cost a fraction of full ray tracing (a guess to measure: reflections are thought to be most of
  today's cost); close to "Per-effect ray-tracing switches" below. (2) Shadow maps from the 2–4
  lamps that dominate the studio, the usual game technique: crisp, directional, cheap, but soft
  shadows need extra filtering. (3) A better ambient occlusion (GTAO): darker crevices, still no
  cast shadows.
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
- Better slow motion (discussed with the owner, 2026-12-05): View → Speed (1/10, 1/100) shows
  each 8.3 ms lift as under a second, then a wait. First choice: pause, with arrow keys to step
  a beat (1/6 s) forward or back, or a few ms through the lift. Then a speed slider from 1/1000
  to ×60 or ×3600; fast-forward shows the hour and center wheels turn, the hands then snapping
  back to real time. Rejected: slowing only during the lift (distorts the balance's swing).
  A timeline to drag overlaps with stepping. All of it is the App's clock; Movement still only
  takes a time. Small enough to be one step, perhaps late in Part 1 to help check the
  escapement.
- A labeled mode naming each part when hovered, as in Ciechanowski's article.
- **Planned: step 15.** A moving light (owner, 2026-12-05): a slow sweep, or a sunbeam through a window, dragging
  highlights across the polished parts. Shows off step 7's materials best; do it right after
  step 7.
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
- **Planned: step 14b.** Less grain around the escapement in the window's accumulated ray tracing (owner noticed,
  2026-12-05: the rest looks very clean). The escape wheel's half-tooth jumps and the balance's
  swing keep uncovering pixels there, which start again from one sample. Fixes: more samples a
  pixel only where history is short (tracing took under 4 ms a frame full screen, against 8.3
  for 120 Hz), or a wider blur for those pixels. Fits step 7d or a tuning session
  ([ray-tracing.md](features/ray-tracing.md)).
- **Planned: step 14b.** Let still parts keep sharpening in the window's accumulated ray tracing (owner, 2026-12-05):
  past the 32-frame cap, a pixel whose surface hasn't moved and whose rays met nothing that moved
  recently keeps averaging (hundreds of frames, in a 32-bit history), so plates and bridges settle
  as clean as a still a few seconds after a drag. Limited to such pixels because a still plate
  reflecting the swinging balance would otherwise trail a ghost. Pairs with the grain entry above
  as one accumulation-tuning step.
- **Planned: step 14a.** Dynamic resolution (owner, 2026-12-07): on a GPU that can't hold the
  chosen frame rate at one path a pixel, trace a smaller image and enlarge it with MetalFX's
  temporal scaler (`MTLFXTemporalScaler`, variable input size), the size floating frame to frame
  (paths go first, then resolution). Found on an M4 Pro Mac mini with a 5K display: full screen
  (6144 × 3456 pixels, about 21 million) holds 30 fps at one path with the GPU 90% busy, so 60
  and 120 can't hold ([performance.md](features/performance.md), "On an M4 Pro"). The owner's
  Foldscape project (MIT, same owner) already does dynamic MetalFX scaling; reuse it. Open
  questions: the scaler replaces the temporal antialiasing in scaled frames; the accumulation
  runs at the smaller size; sharpness, since MetalFX's denoiser softened the picture. Step 11b-2
  measured enlarging at 4–8 ms on the M4 Max and didn't build it because that GPU keeps up.
- Part paths with View → Ray Tracing Paths → Fill the GPU (step 12b, 2026-12-06): it adds whole
  paths a pixel only, so at 120 fps full screen, where one path takes 89–98% of the frame
  (7.43 to 8.19 of 8.33 ms), the remaining 0.1 to 0.9 ms goes unused. A second path on part of the pixels (a checkerboard, or
  where the history is short, as in the grain entry above) would use it. For step 14b: the
  accumulation weighs every frame alike, though Fill the GPU's frames may carry 1 to 16 paths;
  weighting by paths would let a richer frame count for more.
- **Planned: step 13.** Per-effect ray-tracing switches (owner asked, 2026-12-05): reflections, shadows and ambient
  occlusion as separate options. Shadows and ambient occlusion are one thing here (the studio
  blocked), and on metal the darkening comes from the reflection ray, so the honest split is two:
  Shadows (a hit darkens, the part isn't shaded) and Shadows and Reflections. Saves little GPU time
  (tracing is 2 to 4 ms a frame); a look choice more than a speed one.

## Working on the project

- A screen saver version of the app. Owner, 2026-12-06: not realistic while ray tracing runs the
  GPU this hard (it would drain a battery), not a big deal. If tried later: 30 fps (View → Frame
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

## Not wanted

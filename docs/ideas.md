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
- The balance's swing shrinking as the mainspring runs down (running time: 53 hours,
  ETA's CT 6497-2; the -1's document gives 46 hours minimum), with a way to wind it.
- Motion blur on the fast parts (balance, escape wheel), as glclock does.
- Shadows without full ray tracing (owner, 2026-12-06: "The non-raytraced version could use some
  work. There's got to be a better way to do shadows."). Merges two earlier entries: real cast
  shadows from the studio's brightest softbox (owner, 2026-12-05), and per-effect ray-tracing
  switches (owner asked, 2026-12-05). Today, with ray tracing off, the only darkening is ambient
  occlusion ([ambient-occlusion.md](features/ambient-occlusion.md)): no direction, so the dial ring
  over the center wheel throws no shadow, and a part off screen or hidden casts nothing.
  - **Recommended: ray-traced occlusion in place of the screen-space estimate.** Keep ambient
    occlusion's half-size pipeline (blur, upsampling, diffuse and specular occlusion, all already
    built) but fill its occlusion image with shadow rays against the existing acceleration
    structures (`SceneAccelerationStructures`) instead of the screen's distances: a few rays per
    half-size pixel towards the studio (weighted to its lamps, so shadows have their direction),
    and on metal one ray along the reflection, where a hit darkens and isn't shaded. No reflections
    of neighbors. This is also the honest per-effect split asked for on 2026-12-05: View → Ray
    Tracing with three choices, Off (ambient occlusion), Shadows (this) and Full. M3 or later is
    required anyway, so every Mac that runs Lepine can trace these rays. Shadows are the usual
    first use of ray tracing in hybrid renderers, at one ray a pixel, filtered (Barré-Brisebois et
    al., "Hybrid Rendering for Real-Time Ray Tracing", *Ray Tracing Gems* ch. 25, 2019).
    What the owner would see: the dial ring's soft shadow on the center wheel, the plate darkening
    under bridges even when their edge is off screen, steel in deep gaps going dark as ray-traced;
    still no gilt wheels mirrored in the steel.
  - GPU time at 4080 × 2422 on the M4 Max, `--render` with nothing else using the GPU
    (2026-12-06, three runs each). Measured: ambient occlusion (today's Off) 3.0–3.6 ms; plain
    studio 2.8–3.0 ms; full ray tracing (`window`) 6.7–6.8 ms. Measured with throwaway changes,
    since removed: the ray-traced pipeline with the tracing kernel skipped, 3.8–3.9 ms (so the
    full-size surface pass and accumulation cost about 1 ms over the plain studio, and tracing
    about 2.9 ms); with one reflection ray a path instead of two, 5.8 ms (the second bounce costs
    about 1 ms, so one ray a full-size pixel with hit shading costs about 1.9 ms). Estimated, not
    measured: the recommended mode at 3.5–4.5 ms (a quarter of the pixels, shadow rays that stop
    at any hit and shade nothing, plus ambient occlusion's existing blur), about 60% of full ray
    tracing. Noise is the risk: too few rays and the shadow speckles; the antialiasing's frame
    history (step 7d-1) averages some of it.
  - Not recommended: **shadow maps** from the studio's brightest lamps, filtered soft with PCSS
    (Fernando, "Percentage-Closer Soft Shadows", SIGGRAPH 2005 sketch). Measured from
    `studio_small_09_2k.hdr` (luminance weighted by solid angle, 2026-12-06): the big softbox holds
    25% of the studio's light, the next two 6.6% and 5.8%, the rest is spread out; so the three
    lamps would shadow under 40% of the light. They'd have to be cut out of the studio image and
    drawn as separate area lights to avoid counting them twice, a second lighting model that the
    ray-traced picture doesn't share, and at 0.1 mm gaps the usual shadow-map artifacts (acne,
    detached shadows) need careful tuning. More work for a partial result.
  - Not recommended alone: **GTAO with bent normals** (Jimenez et al., "Practical Realtime
    Strategies for Accurate Indirect Occlusion", Activision, 2016): more accurate ambient occlusion
    than the current SAO at about the same cost (0.5 ms at 1080p on a PS4 in the paper; bent
    normals add about 25% in Intel's XeGTAO), but still only what the screen shows and still no
    cast shadow, so it doesn't answer the owner's question.
  - Open before planning: how many rays per half-size pixel keep shadows clean while turning; and
    whether Shadows then becomes the window's default instead of Full (`state.md`'s open
    question).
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
- A moving light (owner, 2026-12-05): a slow sweep, or a sunbeam through a window, dragging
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
- Less grain around the escapement in the window's accumulated ray tracing (owner noticed,
  2026-12-05: the rest looks very clean). The escape wheel's half-tooth jumps and the balance's
  swing keep uncovering pixels there, which start again from one sample. Fixes: more samples a
  pixel only where history is short (tracing took under 4 ms a frame full screen, against 8.3
  for 120 Hz), or a wider blur for those pixels. Fits step 7d or a tuning session
  ([ray-tracing.md](features/ray-tracing.md)).
- Let still parts keep sharpening in the window's accumulated ray tracing (owner, 2026-12-05):
  past the 32-frame cap, a pixel whose surface hasn't moved and whose rays met nothing that moved
  recently keeps averaging (hundreds of frames, in a 32-bit history), so plates and bridges settle
  as clean as a still a few seconds after a drag. Limited to such pixels because a still plate
  reflecting the swinging balance would otherwise trail a ghost. Pairs with the grain entry above
  as one accumulation-tuning step.

## Working on the project

- A screen saver version of the app.
- Wrap the built binary in a minimal `.app` (an `Info.plist` in `build/`) so desktop-control
  tools can drive menus and dragging, and Claude can check View → Frame, Dial and Speed itself
  instead of the owner trying them by hand after each step. Untested guess that this is enough
  (workflow retro, 2026-12-05).

## Not taken

Suggestions (from reviews, outside readers, earlier sessions) that were weighed and turned down,
each with the reason, so they aren't raised again without a new one.

## Not wanted

# Parked ideas

<!-- template:start intro -->
One line each, with what it relates to. Not part of the plan until promoted into `plan.md`
(`CLAUDE.md`, "How we work"). Bugs are in [bugs.md](bugs.md) and tiny changes in [tweaks.md](tweaks.md), not here.
Ideas promoted into the plan are marked **Planned: step N**; built ideas are deleted from here
(the feature page says what was built).
<!-- template:end intro -->

## The watch

- Ray-traced ruby jewels with true refraction. **Planned: step 7c.** (A crystal belongs with
  the case, below.)
- A case, crystal and crown, with the case back opening to show the movement. glclock's hinged
  lid and reflective crystal are a reference for the look (`ASSETS.md`).
- A tick sound on each beat.
- The balance's swing shrinking as the mainspring runs down (running time: 53 hours,
  ETA's CT 6497-2; the -1's document gives 46 hours minimum), with a way to wind it.
- Motion blur on the fast parts (balance, escape wheel), as glclock does.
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
- A third calibre, the ETA 2824-2 (or the compatible Sellita SW200-1), an automatic with a
  date and center seconds (owner's research, 2026-12-05: `reference/research/eta-2824-2-research.md`,
  not in git). Best after 6e, once two calibres have been used for a while. Open before planning:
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

# Tweaks

Tiny changes noticed while using or reading the project: a default, a label, a range, a stale
comment. They are done together in one housekeeping session (`docs/plan.md`, Part 2). An entry
says what was seen, where and when, and what to do. A finished tweak is deleted from here in the
commit that makes it. Bugs are in [bugs.md](bugs.md); bigger ideas in [ideas.md](ideas.md).

- `ReferenceImageTests` builds a new `MovementScene` (every mesh, the frame's included) for each
  of its 5 cases: 141 s of a full test run (2026-12-05, workflow retro). Build one scene and
  share it across the cases; expected well under a minute. Then shorten the timing note in
  `docs/howto.md`, "Tests".

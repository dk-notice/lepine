# Bugs

Known faults that are not fixed yet. Each gets a short session of its own: reproduce it first,
with a failing test if at all possible, then fix it; the test stays (`docs/plan.md`, Part 2). An
entry says what was seen, where and when, whether it has been reproduced, and a first guess at the
cause. A fixed bug is deleted from here in the commit that fixes it. Limits accepted on purpose
are not bugs: they are under "Known limits" on the feature's page in [features/](features/).

- **Renders aren't exactly repeatable** (seen 2026-12-05, after step 6b). Two `--render`s of the
  same scene at 10:08:30 differ in about 50 pixels of 256,000 by more than the reference test's
  tolerance (most in `back-ring`, a few in `dial-ring` and `dial-none`; none with the frame off
  or the full dial). Reproduced by rendering twice and comparing with
  `scripts/compare-images.swift`. Within the test's 0.2%, so nothing fails. First guess:
  coincident faces fighting in the depth test, as jewels fill their holes exactly and settings
  sit flush in theirs.

# Build plan

What gets built, in order. Each step ends with something the owner can see or try (or a measured
result), committed. Finished steps are listed in the table below. How each feature works now, how
it was checked and why it is built that way (its "Decisions") is on its page in
`docs/features/`; the detail of a step is in its merge commit (`git log --grep "Step 7"`).

**Status:** not started; step 0 (`/start-project`) is next.

## Finished steps

| Step | What it built |
|---|---|

## Batch-end checks

One line per check: when, what it covered, how many points came back and where each went.

# Part 1 — a first working version

<!-- step 0: steps 1…N, each a heading "### N — Short name" with a few lines: what it builds, what
the owner will see, how it's tested. Tag `v1.0` when Part 1 is done. -->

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

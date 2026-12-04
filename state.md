# State

Updated: <date> (<what just finished>)

A current snapshot, rewritten at the end of every step, never appended to. How a feature behaves
belongs on its page in `docs/features/`; working rules are in `CLAUDE.md` and `docs/plan.md`.
Don't repeat those here: point to them.

Keeping it short without losing anything:
- **"Now" covers the current batch only.** Finished batches are in `docs/plan.md`'s table; a
  finished step's detail is on its feature page and in its merge commit.
- **Nothing here repeats another doc.** A line that would is a pointer instead.
- **Rules are never cut to save space.** A rule leaves this file only to a place every session
  reads, or when a test enforces it (then name the test).
- **Before deleting a line, give it a home** if it holds anything not written elsewhere (a feature
  page, `docs/plan.md`, `docs/ideas.md`, `docs/tweaks.md`).
- At each batch end, a fresh agent lists stale or repeated lines (`docs/howto.md`, "Batch-end
  checks").

## Now

- Template not yet set up: run `/start-project`.

## Decisions that steer future work

Only what a step in any area must respect, one line each, with who decided and when.

### Project

- Git: `main` plus one branch per step, deleted after its merge. Claude pushes `main` after a
  merge that passed its tests; never force-pushes. A push refused by GitHub (secret scanning) is
  never bypassed: stop and tell the owner.
- Worktrees are off by default: one session at a time works in the main checkout on a step
  branch (`CLAUDE.md`, "How we work").

### Rules a step in any area can break

<!-- Filled in as the project grows: invariants that a change in one place can silently break
elsewhere, each with the test that guards it. -->

### Owner decided: ask before changing

## Owner's direction

<!-- What the owner wants the project to become, in their words. -->

## Open questions

## Known limits

## Workflow changes to upstream

Changes to how we work that aren't specific to this project, to copy back into
`dk-notice/claude-project-template`. Delete a line once it's been copied.

## Where things are

| Doc | Holds |
|---|---|
| `docs/plan.md` | Finished steps, the current batch, later batches |
| `docs/features/` | One page per feature, with its Decisions |
| `docs/how-it-works.md` | Terms, folders, layers |
| `docs/howto.md` | Testing, checking it works, docs for a step, batch-end checks |
| `docs/testing.md` | What's tested and what isn't |
| `docs/ideas.md`, `docs/bugs.md`, `docs/tweaks.md` | Parked ideas, known bugs, tiny changes |

## Machine setup

<!-- step 0: tool versions, signing, anything a fresh machine needs. -->

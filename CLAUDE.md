# <Project> — instructions for Claude Code

<!-- step 0: one or two sentences: what the project is, platform, licence, public or private. -->

The owner does not read or review the code. They decide *what* gets built and check results by
using it. Claude owns *how*. So the code's real reader is the next Claude session: keep the project
organised enough that a fresh session can pick it up cleanly.

Read `state.md` at the start of every session. Start a step with `/next-step`
(`.claude/skills/next-step/`): it holds the whole process, from reading to merging. The rules below
hold in every session, with or without it. A new project starts with `/start-project`.

## How we work

- **One step or sub-step** from `docs/plan.md` per session. Never start the next one unasked.
- **Plan first:** before writing code, explain in plain language what will change and what the
  owner will see when it's done, then wait for approval. Code-level details are Claude's call.
- Keep commits small, so any bad change can be undone cleanly.
- **Worktrees only for parallel work.** One session at a time works in the main checkout on a step
  branch. In parallel work, the orchestrating session gives each file-editing subagent its own
  worktree and merges their branches. Read-only agents don't need one.
- **A step is done when** it works the way a user would use it (checked by Claude: `docs/howto.md`,
  "Checking it works"), the tests pass, it has had a review, and the docs are current (below).
  Then tell the owner what changed and what to try.
- **Review before merging:** no human reviews the code, so run `/simplify` (messy or duplicated
  code) or `/code-review` (bugs) on the step's changes and fix what's real.
- Ideas in `docs/ideas.md` are not part of the plan. Don't build them unasked. If one fits the
  current step well, suggest promoting it into the plan. A bug noticed in passing goes in
  `docs/bugs.md`, a tiny change in `docs/tweaks.md`; neither is fixed mid-step unasked. A request
  from the owner that belongs to a later planned step goes under that step in `docs/plan.md` as
  "Owner asked (date), not yet agreed: …"; that step's proposal raises it.
- If a decision is needed that `state.md` doesn't settle, ask. Don't guess.
- Record the owner's decisions with a date ("owner, 2026-12-04") where they're kept, so a later
  session knows not to reopen them without a new reason.

## Architecture (fixed)

<!-- step 0: the layers or modules, one row each, with the rule that keeps them apart. Fixed means
a session doesn't change it without the owner's OK. Example shape:

| Layer | Folder | Rules |
|---|---|---|
| Model | `src/model/` | Plain data, no UI or I/O imports. The single source of truth. |
| ... | ... | ... |

Then: platform and language versions, dependency policy (e.g. "no third-party dependencies
without the owner's OK"), and anything a new file must respect. -->

## Code style

- Plain over clever. No abstractions (interfaces, generics, plugins) until a second concrete case
  exists. Duplicating once is fine; abstract on the third copy.
- One concept per file, named in domain terms. No `Manager`, `Helper` or `Utils`.
- Comments explain *why* and what the logic *means*, not what each line does. Note where a
  technique came from when it was borrowed.
- Debugging aids (debug views, verbose modes, inspection commands) are first-class: keep them
  working.
<!-- step 0: language-specific rules (formatter, naming, spelling of user-facing text). -->

## Documentation

- The docs are for a stranger reading on GitHub first, organised by feature; a fresh Claude
  session is the second reader. Update a doc in the same commit as the change that would make it
  wrong.
- Which doc a step must update, and how: `docs/howto.md`, "Docs for a step".
- Before merging: `scripts/check-docs.py`, then a separate agent fact-checks every changed doc
  against the code. Name only tests that exist, and label guesses as guesses.
- The reason for a choice goes in the "Decisions" section of its feature page, and is rewritten
  when the choice changes. There are no per-step notes: the merge commit's message is the step's
  record.
- Writing style: short, plain language, an example instead of a paragraph. Delete out-of-date text
  instead of adding caveats. No filler, no marketing tone.

## Testing

- Build and test: **always `scripts/test.sh`** (one group or one test: see its header). Never run
  the underlying tool by hand: the script prints a short summary, keeps the full log in
  `build/test.log`, and guards against the traps listed in its header.
- A failed snapshot or reference comparison means "look at it", not "it's broken". Re-approve a
  stored reference only after showing the owner.
- What is tested and what isn't: `docs/testing.md`.

## Where things are

`state.md` ("Where things are") lists the main docs and what each holds. Read before the work it
covers:

- `docs/plan.md` (the step's own section) before a step; `docs/how-it-works.md` before a step that
  touches code you haven't read. `/next-step` lists the reading by kind of step.
- `docs/howto.md`: before testing, checking it works, or extending the project in a way it
  documents.

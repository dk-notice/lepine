# Claude project template

A starting point for a project built with Claude Code, taken from the Foldscape workflow
(`dk-notice/foldscape`, steps 0–34). The owner decides *what* gets built and checks the results;
Claude decides *how*, and keeps the repository organised for the next Claude session.

## Starting a project from it

1. On GitHub: **Use this template → Create a new repository**.
2. Create a Claude Code environment for the new repository.
3. In the first session, type **`/start-project`**. It interviews you about the project, fills in
   the placeholders (`CLAUDE.md`'s architecture, the test command, `docs/plan.md`'s first steps,
   `state.md`), deletes this file and commits the result as step 0.
4. From then on, start every session with **`/next-step`**.

## What's in it

| File | What it holds |
|---|---|
| `CLAUDE.md` | The rules every session follows: how we work, architecture (filled in at step 0), code style, docs, testing |
| `state.md` | A current snapshot: where things stand, decisions that steer future work, open questions. Rewritten, never appended |
| `.claude/skills/start-project/` | Step 0: turns the template into a project |
| `.claude/skills/next-step/` | The whole session loop: read → propose → wait → build → check → review → docs → merge |
| `.claude/settings.json` | Denies MCP servers a coding project doesn't need, to keep context small |
| `docs/plan.md` | Finished steps, the current batch, outlines of later batches |
| `docs/ideas.md`, `docs/bugs.md`, `docs/tweaks.md` | Parked ideas, known bugs, tiny changes. Nothing here is built mid-step |
| `docs/features/` | One page per feature, each with a "Decisions" section |
| `docs/howto.md` | How to test, check on screen, write the docs for a step, run batch-end checks |
| `docs/testing.md`, `docs/how-it-works.md` | What's tested; terms and layout of the code |
| `scripts/check-docs.py` | Mechanical doc checks: links, anchors, named files, no built ideas left parked |
| `scripts/test.sh` | The one way to build and test. A stub until step 0 fills it in |

## Improving the template

The workflow will change inside real projects. When a session changes a rule that isn't specific
to its project (in `CLAUDE.md`'s "How we work", a skill, or `docs/howto.md`'s generic sections),
`/next-step` notes it in `state.md` under "Workflow changes to upstream". Bring those back here
from time to time.

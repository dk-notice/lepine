---
name: next-step
description: Start the next step of this project the way the owner works - read the project state, find the next step in docs/plan.md (or the one named), propose a plain-language plan and wait for approval, then build, test, check it works, review, update the docs and merge. Use when the owner types /next-step, optionally followed by a step number or a short description of what to work on.
---

# Next step

The owner starts each step with this command (small work uses `/light-step`). Arguments, if any,
name the step or say what to work on ("15", "fix: the export hangs when…"). Without arguments,
take the next unfinished step of the current batch in `docs/plan.md`.

If `TEMPLATE.md` still exists, the project hasn't been set up: run `/start-project` instead.

## 1. Read first (before saying anything about the plan)

First, start from GitHub's latest (`CLAUDE.md`, "How we work"). Then, every step:

- `state.md` in full: current status, decisions, open questions, known limits.
- `CLAUDE.md` (rules), the step's own section of `docs/plan.md` and the top of its part (how
  batches work), and "Tests" and "Docs for a step" in `docs/howto.md`.
- The feature pages in `docs/features/` for the areas the step touches (their "Decisions" say why
  things are as they are), the `docs/ideas.md` entries the step comes from (they often hold
  measurements and sources), and `docs/bugs.md` for an open bug in the same area.
- The code the step touches. Name the files you read in the plan.

Only when the step is of that kind:

- It touches code you haven't read before, or you don't know a term: `docs/how-it-works.md`.
- It's visible to a user: `docs/howto.md`, "Checking it works".
- It adds or changes a test: "Writing a test" there.
- It's a cleanup: "Checking a cleanup" there.
- Anything `docs/howto.md` lists for this kind of step under "Reading by kind of step", and this
  project's additions to a procedure you use ("Project additions" there).

Once you know which step it is, rename the session to the step number and its short name from
`docs/plan.md`, e.g. "Step 17a: Export dialog" (a session-title tool if there is one, such as
`mcp__ccd_session_mgmt__set_session_title` with `session_id` "self"; load it with ToolSearch if
it's deferred). For other kinds of session use the kind and a few words: "Bug: export hangs",
"Cleanup: model". If the plan later splits the step (17 → 17a), rename it again to the sub-step
being built.

## 2. Propose, then stop

- Work on a new branch from `main` in the main checkout (worktrees: `CLAUDE.md`, "How we work").
- **Is there a better way?** (The owner used to ask this every session, and it often paid off.)
  Before proposing, challenge the step as written: is it still the
  right step, given what earlier steps found? Is there a simpler approach, or a standard technique
  the plan misses? Should an idea from `docs/ideas.md` join or replace part of it? What could go
  wrong? Is anything in the plan, `state.md` or the rules now out of date? If the step's section
  has an "Owner asked … not yet agreed" line, put it to the owner in the proposal. Open the proposal with
  **Recommended changes**, each with a one-line reason, or say plainly "None: the plan holds."
  Change the plan only when the owner agrees.
- Explain the plan in plain language, briefly: what will change, what the owner will see when it's
  done, any choice the owner must make (with a recommendation), and how it will be tested
  (including how Claude will check it works).
- If checking it works needs the owner's permission (computer use, quitting their own copy of the
  app: `docs/howto.md`, "Checking it works"), ask for it in the same proposal, so one OK covers
  the plan and the check. When the owner approves, request that access in the same turn, while
  they're at the screen: the grant lasts the session, and a request made after the build often
  goes unanswered.
- If the step is bigger than one session, propose sub-steps (15a, 15b) and do only the first.
- **Stop and wait for the owner's OK.** Code-level details are Claude's call; what gets built is
  theirs.

Kind of session, from the arguments or the plan:
- **Feature step:** the full process below.
- **Housekeeping** (tweaks, small fixes): stop and suggest `/light-step` instead; it has its own,
  shorter process.
- **Bug** too big for `/light-step`: from `docs/bugs.md` or the owner's report. Reproduce it first
  (a failing test if at all possible), then fix; the test stays. Delete its entry from
  `docs/bugs.md` in the fixing commit.
- **Cleanup:** `/simplify` on one area at a time, no behavior change; tests and any stored
  reference outputs must stay identical (`docs/howto.md`, "Checking a cleanup").

## 3. Build

- Small commits, each working. Keep to the architecture in `CLAUDE.md`.
- Anything noticed or asked for that isn't part of the step (a bug, a tweak, an idea, a request
  for a later step) is parked, not built: `CLAUDE.md`, "Nothing outside the step gets built".
- While building, run the tests of what changed (`scripts/test.sh <group>`) after each
  meaningful change; a slow group only when its own code changed. The full `scripts/test.sh` runs
  once before the review (step 5). Work that changes nothing the tests read (`TEST_INPUTS`,
  `docs/howto.md`, "Guards") needs only `scripts/check-docs.py`; with no `TEST_INPUTS` set, run
  the tests anyway.
- A big or reading-heavy step hands self-contained pieces to helpers and keeps only their reports
  here: `docs/howto.md`, "Helpers".

## 4. Check it works

- Use it the way a user would, by the method in `docs/howto.md`, "Checking it works", and look at
  the result (screenshots, output, responses). Unless the owner agreed in the proposal, ask now for
  any access that method needs.
- List what you couldn't check for the owner to check by hand.

## 5. Review and merge

- Run the full `scripts/test.sh` on the branch; all must pass. Then `/code-review` (bugs) or
  `/simplify` (messy code) on the branch's changes, asking it also to flag new tests that
  duplicate another or are slow; fix what's real, and run the full tests again only if a fix
  touched something the tests read (`TEST_INPUTS`, `docs/howto.md`, "Guards"). Give
  `/code-review` its level: `high` for a feature step or a bug fix (`/light-step` uses `medium`).
  `max` and `ultra` only when the owner asks: they cost much more.
- Update the docs: every item of `docs/howto.md`, "Docs for a step", which ends with the
  fact-check and `state.md`. If this step changed how we work in a way that isn't specific to this
  project, add a line under "Workflow changes to upstream" in `state.md`. Tell the owner in one
  line that `state.md` was updated.
- Run `scripts/check-tests.py` on the branch: it fails if tests were removed or skipped. Fix
  that, or, if the owner agreed to a removal, name each test where its message says. Keep its
  "Test cost" line (tests added and gone, full-run time before and after) for the report.
- Merge into `main`, then push. If `git status --short` shows uncommitted changes, stop and
  tell the owner. Otherwise `git checkout main`, `git merge --no-ff <branch> -m "Step NN: …"`,
  then `git push origin main`. The guard accepts the branch's pass when the merge changed nothing
  the tests read (`main` hadn't moved on); if it refuses, run `scripts/test.sh` on `main` and push
  after it passes. Run each as a command of its own and read its result before the next (the
  guard blocks a pipe or `&&` after the merge or the test, and a push the last pass doesn't
  cover). On a conflict, resolve it, check `git status` shows nothing unmerged, commit, then
  test. After the push, delete the step
  branch with `git branch -d <branch>` (lower-case `-d` refuses a branch with work `main` lacks).
  The git rules: `CLAUDE.md`, "Git".
- **CI** (if the project has it): don't wait for GitHub's run: it's slow, and the next session looks at the result when
  it starts (`CLAUDE.md`, "Start from GitHub's latest"). In the report, CI was started, not
  passed. A run that fails is fixed on a new branch, merged the same way; if CI itself is set up
  wrong (a missing tool, not a failing test), say so and fix the workflow in a commit of its own.
- Only in a worktree session (parallel work, rare): merge from where you are, don't `cd` out. The
  first line of `git worktree list` is the main checkout's path; use `git -C <main checkout> …`
  for the merge, test and push, the merge on its own and checked first, as above. If the main
  checkout isn't on `main` or has uncommitted changes, stop and tell the owner.
- Tell the owner what changed and what to try, with the one command that runs it in a `bash`
  code block of its own, so the app shows a Run button (the built result, from `main` after the
  merge, not a command that builds first; how: `docs/howto.md`, "Build and run"), and which
  checks ran (tests, doc checks, fact-check, checking it works; CI started, if any) and which didn't
  (`CLAUDE.md`, "Report only what happened"). Include the "Test cost" line, and say in a few
  words why any new test was needed, and what was merged or removed. Tests that only ever grow,
  or a full run that keeps getting slower, are worth the owner seeing at every step.
- If this step ends a batch: run every check in `docs/howto.md`, "Batch-end checks", and deal
  with what they find; then suggest tagging `main` (`v1.1`, …) and picking the next batch with the
  owner.
- End the report by asking "Wrap up this session?" (buttons "Wrap up" and "Not yet"): the owner
  tries the result first, then wraps up.
- Don't start the next step unasked.
- After the merge, answer quick questions here. Anything that needs research, code or a file change
  goes to a `/btw` side chat or a new session: suggest one rather than growing this session.
- Before the session ends, anything the owner wished for or noticed after trying the step, and
  any advice given in answer (options, a recommendation), goes dated in `docs/ideas.md`,
  `docs/bugs.md` or `docs/tweaks.md`, committed on `main` with `state.md` if it changed; a wish
  for a planned step also gets an "Owner asked … not yet agreed" line there. Otherwise it is lost
  with the session.

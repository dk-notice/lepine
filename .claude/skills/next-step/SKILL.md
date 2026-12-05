---
name: next-step
description: Start the next step of this project the way the owner works - read the project state, find the next step in docs/plan.md (or the one named), propose a plain-language plan and wait for approval, then build, test, check it works, review, update the docs and merge. Use when the owner types /next-step, optionally followed by a step number or a short description of what to work on.
---

# Next step

The owner starts each session with this command. Arguments, if any, name the step or say what to
work on ("15", "housekeeping", "fix: the export hangs when…"). Without arguments, take the next
unfinished step of the current batch in `docs/plan.md`.

If `TEMPLATE.md` still exists, the project hasn't been set up: run `/start-project` instead.

## 1. Read first (before saying anything about the plan)

Every step:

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

Once you know which step it is, rename the session to the step number and its short name, e.g.
"Step 17a: Export dialog" (a session-title tool, if one is available; load it with ToolSearch if
it's deferred). For other kinds of session use the kind and a few words: "Housekeeping: small
tweaks", "Bug: export hangs", "Cleanup: model".

## 2. Propose, then stop

- Work on a new branch from `main` in the main checkout. A worktree only when sessions run in
  parallel (`CLAUDE.md`, "How we work").
- **Is there a better way?** Before proposing, challenge the step as written: is it still the
  right step, given what earlier steps found? Is there a simpler approach, or a standard technique
  the plan misses? Should an idea from `docs/ideas.md` join or replace part of it? What could go
  wrong? Is anything in the plan, `state.md` or the rules now out of date? If the step's section
  has an "Owner asked … not yet agreed" line, put it to the owner. Open the proposal with
  **Recommended changes**, each with a one-line reason, or say plainly "None: the plan holds."
  Change the plan only when the owner agrees.
- Explain the plan in plain language, briefly: what will change, what the owner will see when it's
  done, any choice the owner must make (with a recommendation), and how it will be tested
  (including how Claude will check it works).
- If the step is bigger than one session, propose sub-steps (15a, 15b) and do only the first.
- **Stop and wait for the owner's OK.** Code-level details are Claude's call; what gets built is
  theirs.

Kind of session, from the arguments or the plan:
- **Feature step:** the full process below.
- **Housekeeping:** the list in `docs/tweaks.md`: list them with what each will do, do them
  together, one review, remove them from the list when done.
- **Bug:** from `docs/bugs.md` or the owner's report: reproduce it first (a failing test if at all
  possible), then fix; the test stays. Delete its entry from `docs/bugs.md` in the fixing commit.
- **Cleanup:** `/simplify` on one area at a time, no behaviour change; tests and any stored
  reference outputs must stay identical (`docs/howto.md`, "Checking a cleanup").

## 3. Build

- Small commits, each working. Keep to the architecture in `CLAUDE.md`.
- A bug or tiny change noticed on the way that isn't part of the step goes in `docs/bugs.md` or
  `docs/tweaks.md`, not into the step.
- A request from the owner that belongs to a later planned step is not built now and doesn't
  change that step yet: add one line under that step in `docs/plan.md`, starting "Owner asked
  (date), not yet agreed:", with what is still to settle.
- Run the tests with `scripts/test.sh` after each meaningful change; all must pass.

## 4. Check it works

- Use it the way a user would, by the method in `docs/howto.md`, "Checking it works", and look at
  the result (screenshots, output, responses). Ask the owner first for any access that method
  needs.
- List what you couldn't check for the owner to check by hand.

## 5. Review and merge

- Run `/code-review` (bugs) or `/simplify` (messy code) on the branch's changes; fix what's real
  and re-run the tests. Give `/code-review` its level: `high` for a feature step or a bug fix,
  `medium` for housekeeping. `max` and `ultra` only when the owner asks: they cost much more.
- Update the docs, following `docs/howto.md`, "Docs for a step". Put each key decision and its
  reason in the feature page's "Decisions" section, and add the step to the table of finished
  steps in `docs/plan.md`. There is no separate step note: the merge commit's message is the
  step's record, so start it "Step NN: …" and say what was built and how it was tested, with the
  details of any one-off check. Then run `scripts/check-docs.py`, and a separate agent
  fact-checks every changed doc against the code; fix what it finds.
- Update `state.md` (a current snapshot: rewrite, don't append; follow the rules at its top:
  "Now" is the current batch only, nothing repeated from other docs, rules never cut). If this step changed how we work
  in a way that isn't specific to this project, add a line under "Workflow changes to upstream".
  Tell the owner in one line that `state.md` was updated.
- Merge into `main`, then test `main`. If `git status --short` shows uncommitted changes, stop and
  tell the owner. Otherwise `git checkout main`, `git merge --no-ff <branch> -m "Step NN: …"`,
  then `scripts/test.sh`, and after it passes `git push origin main`. Run the merge as a command
  of its own, with no pipe and no `&&` after it, and read its result before testing: a pipe hides
  a failed merge, and the tests then run on a conflicted checkout. On a conflict, resolve it,
  check `git status` shows nothing unmerged, commit, then test. After the push, delete the step
  branch with `git branch -d <branch>` (lower-case `-d`; never `-D`). Never force-push. If GitHub
  refuses the push, stop and tell the owner; never bypass it.
- Only in a worktree session (parallel work, rare): merge from where you are, don't `cd` out. The
  first line of `git worktree list` is the main checkout's path; use `git -C <main checkout> …`
  for the merge, test and push, the merge on its own and checked first, as above. If the main
  checkout isn't on `main` or has uncommitted changes, stop and tell the owner.
- Tell the owner what changed and what to try. Build the app first (`swift build -c release`,
  after the merge, on `main`) and give the command that runs the built app
  (`.build/release/Lepine …` with its full path), not `swift run` (owner, 2026-12-04).
- If this step ends a batch: run the batch-end checks in `docs/howto.md` (code-only read of the
  docs, fresh-eyes code review, trimming `state.md`, and any project-specific ones listed there), deal with what they
  find, note each under "Batch-end checks" in `docs/plan.md`; then suggest tagging `main`
  (`v1.1`, …) and picking the next batch with the owner.
- Don't start the next step unasked.

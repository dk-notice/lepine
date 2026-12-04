# How to check, measure and extend

## Build and run

<!-- step 0 -->

## Tests

Always `scripts/test.sh` (`CLAUDE.md`, "Testing"). <!-- step 0: the forms for one group and one
test, where the log and results go, traps the script guards against. -->

## Writing a test

<!-- step 0: framework, where tests live, naming, helpers. Grows as the project does. -->

- A test checks behaviour a user would notice or a rule a later change could break silently. Name
  it as a sentence about that behaviour.
- A bug fix comes with a test that fails before the fix.

## Checking it works

<!-- step 0: how Claude uses the result the way a user would. For example: computer use on a
desktop app (ask the owner for access first; what it can and can't do), a browser on a local web
page, running a command and reading its output. List what Claude can't check, so the owner knows
what to try by hand. -->

## Docs for a step

Every step leaves the docs as true as the code (`CLAUDE.md`). Before merging:

1. **Feature page** (`docs/features/`) of each feature the step changed: what it does, how to use
   it, how it works, files, how it was checked, not checked, known limits, decisions (template in
   `docs/features/_template.md`). A new feature gets a new page, listed in
   `docs/features/README.md`.
2. **README** if a user would see the change.
3. **`docs/testing.md`** if a suite, a kind of test or a gap was added or removed. Name only tests
   that exist.
4. **`docs/how-it-works.md`** for any change to terms, folders or layers.
5. **Decisions and the plan's table.** Every choice of the step that a later change could undo by
   mistake goes in the "Decisions" section of its feature page: the choice, the reason, the number
   or the rejected alternative, and the step number, in one to four lines. When a later step
   changes a decision, rewrite the entry; don't add a second one. Add a row to `docs/plan.md`'s
   table of finished steps. What was built and how it was tested go in the merge commit's message
   (start it "Step NN: …"). A count of things in the code ("51 settings") goes stale unseen: write
   one only where a test or `scripts/check-docs.py` holds it, or say what to count.
6. **One-off checks** leave nothing in the repository: a fault planted to prove a test catches it,
   a before/after comparison, a timing, a throwaway test. Give each one line under "How it was
   checked" on the feature page, saying what was done and what happened, ending "(one-off, step
   NN)"; the details go in the merge commit's message. Tell the fact-check agent to check only
   that the tests and files such a line names exist.
7. **Fact-check:** run `scripts/check-docs.py`, then a separate agent reads every changed doc
   against the code and lists what's wrong or missing; fix the real ones.
8. **`state.md`:** a current snapshot; rewrite, don't append. Decisions a later step must respect
   stay there; how a feature behaves belongs on its page.

## Checking a cleanup

A cleanup must not change behaviour. Before starting, record what the code produces on the old
commit (stored reference outputs, a throwaway test that writes results to a file in a stable
form, e.g. JSON with sorted keys); do the same on the new commit and compare byte for byte. Delete
the throwaway test and record the check as a one-off ("Docs for a step", 6). A tidy-up that could
change a result's last digit is left alone, even where the code repeats itself.

Areas can be tidied in parallel, each on its own branch and worktree, if each owns one set of files
and touches no other: a change that needs another area's files is written down and made after the
merge.

## Batch-end checks

Before tagging a batch (`docs/plan.md`, Part 2). Note what each found under "Batch-end checks" in
`docs/plan.md`.

### Code-only read of the docs

Fresh agents, each given one group of docs (for example the README and `how-it-works.md`; a few
feature pages each; `testing.md` and `howto.md`) and told to read only those docs and the code: no
`state.md`, no `plan.md`. Each lists every place where a doc and the code disagree, with the file
and line on both sides. Run `scripts/check-docs.py` first, so the agents needn't check links and
names. Check each finding against the code, fix the docs (or note a code fault in
`docs/bugs.md`), and commit before the tag. Then one more agent checks the corrections themselves:
corrections are often wrong or loose.

### Fresh-eyes code review

The review of each step looks at that step's changes; this one looks at the whole code with no
history, which catches faults that many step reviews pass.

1. Start one fresh agent with the repository only: the code, the README and `CLAUDE.md` (so it
   knows the fixed architecture). No `state.md`, `docs/plan.md` or `docs/ideas.md`.
2. Ask for at most ten points, most serious first, each with the file and line, what could go
   wrong (a concrete case) and a suggested fix: places where a future change breaks something
   silently, rules that live in the wrong layer, code that two places must keep in step by hand,
   tests that would pass while the behaviour is wrong. Not style, not naming.
3. Check every point against the code. Then sort them:
   - real and small: fix now, with a test where one fits, before the tag;
   - real and bigger: propose a step to the owner, or park it in `docs/ideas.md` with the reason;
   - not taken: add it to "Not taken" in `docs/ideas.md` with the reason, so it isn't raised
     again. Points already on that list are dropped without a note.

### Trimming `state.md`

One fresh agent reads `state.md` against `docs/plan.md`, the feature pages and the code, and
*lists* (doesn't edit): lines about finished batches, lines that repeat another doc, and lines
that are no longer true. Check each one against the rules at the top of `state.md`: a line that
holds something written nowhere else gets a home before it's deleted; rule sections are never cut
to save space. Then rewrite and note the result (lines before and after) under "Batch-end checks".

### Project-specific checks

<!-- step 0 or later: e.g. a validation or sanitizer run of the whole suite, a dependency audit. -->

# Lepine — instructions for Claude Code

Lepine is a macOS app that shows open pocket-watch movements (brass, steel and ruby), picked from
a Movement menu, rendered with Metal, ray-traced on M3 and later. The ETA 6497 first; no second
movement until the 6497 and the app's features are complete (owner, 2026-12-05). Every wheel turns at its true speed and the
hands show the real time. Swift, macOS 27, MIT license, public repository (`dk-notice/lepine`).

<!-- template:start rules -->
<!-- Shared by every project made from dk-notice/claude-project-template; /update-from-template
replaces this block. Don't edit it here: this project's own rules go below the block, and a change
meant for every project goes under "Workflow changes to upstream" in state.md. -->

The owner does not read or review the code. They decide *what* gets built and check results by
using it. Claude owns *how*. So the code's real reader is the next Claude session: keep the project
organized enough that a fresh session can pick it up cleanly.

Start every session from GitHub's latest (below, "How we work"), then read `state.md`. Start a step with `/next-step`
(`.claude/skills/next-step/`): it holds the whole process, from reading to merging. The rules below
hold in every session, with or without it. Small work (tweaks, small bugs) starts with
`/light-step` instead: Claude reads, offers a menu, and the owner picks. A new project starts with
`/start-project`; an existing project being taken over (`TAKEOVER.md` exists), with
`/takeover-project`.

## How we work

- **Start from GitHub's latest.** Other sessions (on another computer, or in the cloud) push to
  GitHub too. A session-start hook (`scripts/session-start.py`) fetches and reports where `main`
  stands and the last CI run; it changes nothing. Before reading `state.md`, act on it: behind,
  `git pull --ff-only` on `main` (the guard refuses a new branch from a `main` that's behind);
  diverged or uncommitted changes, stop and tell the owner; CI
  failed, tell the owner, and fixing it comes before anything else. No report in the context:
  do the check by hand (`git fetch`, `gh run list --branch main --limit 1`). Then list the
  project's other running sessions (the app's session list, if the session has one): if one is
  working in the main checkout (a step branch, a merge), tell the owner before starting anything
  there. Several sessions sharing one checkout show up otherwise only as a half-finished merge.
- **One step or sub-step** from `docs/plan.md` per session. Never start the next one unasked.
- **Plan first:** before writing code, explain in plain language what will change and what the
  owner will see when it's done, then wait for approval. Code-level details are Claude's call.
- Keep commits small, so any bad change can be undone cleanly.
- **Worktrees only for parallel work.** One session at a time works in the main checkout on a step
  branch. In parallel work, the orchestrating session gives each file-editing subagent its own
  worktree and merges their branches. Read-only agents don't need one. While a step is in
  progress the main checkout is on the step branch, so the owner shouldn't build or run the
  project from it until the merge.
- **Side sessions** (a `/btw` side chat or a fork beside a step session) don't edit `.claude/`,
  `CLAUDE.md`, code or docs: they share the checkout, and `.claude/` edits are blocked there. They
  send what they found or decided (ideas, bugs, tweaks, research, a workflow change, written out
  exactly) to the step session with SendMessage, and the step session commits it. Don't ask the
  owner which.
- **A step is done when** it works the way a user would use it (checked by Claude: `docs/howto.md`,
  "Checking it works"), the tests pass, it has had a review, and the docs are current (below).
  Then tell the owner what changed and what to try.
- **Review before merging:** no human reviews the code, so every step's changes get a review
  (`/code-review` for bugs, `/simplify` for messy or duplicated code; which level: `/next-step`,
  step 5) and what's real is fixed.
- **Nothing outside the step gets built.** Ideas in `docs/ideas.md` are not part of the plan: don't
  build them unasked; if one fits the current step well, suggest promoting it. A bug noticed in
  passing goes in `docs/bugs.md`, a tiny change in `docs/tweaks.md`; neither is fixed mid-step
  unasked. When the owner raises a new idea, say which planned step or batch it would fit (or
  that it fits none, and why), and let the owner choose between a line in `docs/plan.md` and
  `docs/ideas.md`. A request from the owner that belongs to a later planned step is not built now and
  doesn't change that step yet: add one line under that step in `docs/plan.md`, "Owner asked
  (date), not yet agreed: …", with what is still to settle, and tell the owner in one line that
  it was noted and where. That step's proposal asks about it as an open question, not as part of
  the plan; agreed, the line is rewritten into the step; declined or not taken up, it is deleted.
- **New exposure is the owner's call.** A change that makes the project read files or data other
  people made, accept connections (even a local server or socket), store a secret or personal
  data, or run outside code (plugins, scripts, downloaded models) needs the owner's OK, even
  inside an agreed step: say so in plain words, name the maintained library that handles the
  hard part, and once agreed add a line to "Exposure" below. Never write our own cryptography,
  login or session handling, or decoder for a format that comes from outside (images, archives,
  documents).
- **Git:** `main` plus one branch per step, deleted after its merge (`git branch -d`). The guard
  (`scripts/guard.py`, `docs/howto.md`, "Guards") blocks force-push, `-D`, `--no-verify`, a
  push to `main` that no full `scripts/test.sh` pass covers, a merge into `main` before the
  branch's checks and tests passed, and a commit that holds a key or token. Beyond it: an unmerged branch
  the owner agreed to drop is tagged (`git tag dropped/<branch> <branch>`), the tag pushed, and
  the owner given the `git branch -D` line to run; if GitHub refuses a push (secret scanning,
  say), stop and tell the owner, never work around it. The merge commands and their order:
  `/next-step`, step 5.
- **Report only what happened.** Tell the owner which checks ran and which didn't; never report a
  check that didn't run as passed. Never present partial or placeholder behavior as working, in
  the app or in a report.
- **Two tries, then stop.** If two different fixes for the same failing test or check haven't
  worked, stop and tell the owner what fails and what was tried.
- **Buttons for choices.** When the owner has to approve, choose, or pick what comes next, ask
  with the question tool (clickable options) if the session has one: two to four options, the
  recommended one first and marked "(Recommended)", each a short label with a one-line effect.
  The box can hide what was written before it, so explain first and make each question and its
  options make sense on their own. Buttons are for a quick pick between things already explained:
  when the owner asks a question or needs a recommendation, answer it in the reply, and ask in
  plain text. Ask in plain text too when there's no such tool or the answer is open-ended (a
  name, a description). Don't hand the owner a prompt to copy unless it's meant for a different
  session.
- **Look facts up; ask for decisions.** When a fact is uncertain (a spec, an API, a measurement),
  look it up online first and use it if a source is convincing, saying where it came from. Ask the
  owner for decisions `state.md` doesn't settle (never guess one), or when sources conflict.
- Record the owner's decisions with a date where they're kept, so a later session knows not to
  reopen them without a new reason, and say how each was made: "owner, 2026-12-04" only for what
  the owner chose or said themself; "recommended, owner OK'd, 2026-12-04" for a recommendation
  they accepted. A decision the owner doesn't remember making is open again if they ask.

## Code style

- Plain over clever. No abstractions (interfaces, generics, plugins) until a second concrete case
  exists. Duplicating once is fine; abstract on the third copy.
- One concept per file, named in domain terms. No `Manager`, `Helper` or `Utils`.
- Comments explain *why* and what the logic *means*, not what each line does. Note where a
  technique came from when it was borrowed.
- Debugging aids (debug views, verbose modes, inspection commands) are first-class: keep them
  working.

## Documentation

- The docs are for a stranger reading on GitHub first, organized by feature; a fresh Claude
  session is the second reader. Update a doc in the same commit as the change that would make it
  wrong.
- Which doc a step must update, how decisions are recorded, and the fact-check before merging:
  `docs/howto.md`, "Docs for a step". There are no per-step notes: a step's record is its row in
  `docs/finished.md` and its merge commit's message. `docs/plan.md` holds only the work ahead.
- Name only tests that exist (`scripts/check-tests.py` catches a removed or renamed one still
  named), and label guesses as guesses.
- Writing style: short, plain language, an example instead of a paragraph. Delete out-of-date text
  instead of adding caveats. No filler, no marketing tone.

## Testing

- Build and test: **always `scripts/test.sh`** (one group or one test: see its header), as a
  command of its own. It prints a short summary, keeps the full log in `build/test.log`, and
  guards against the traps listed in its header; the guard blocks running the tool by hand.
- A failed snapshot or reference comparison means "look at it", not "it's broken". Re-approve a
  stored reference only after showing the owner.
- **Never delete, weaken, skip or mark as expected-to-fail a test to make a check pass.**
  `scripts/check-tests.py` catches a removed or newly skipped test; a weakened one only a review
  catches. Removing a test is a change of its own, agreed with the owner, that names each test
  removed in `docs/testing.md`; a renamed test is listed there under "Renamed".
- How to write a good test: `docs/howto.md`, "Writing a test". What is tested and what isn't:
  `docs/testing.md`.
- **CI, if the project has it** ("Testing in this project" says whether): every push and pull
  request on GitHub runs `scripts/test.sh`, `scripts/check-tests.py` and `scripts/check-docs.py`
  (`.github/workflows/ci.yml`), on GitHub's machines: an independent check that the tests pass.
  Sessions don't wait for it (it's slow); the next session looks at the result when it starts
  ("Start from GitHub's latest"). A red run on `main` is fixed before anything else. Without CI,
  the full `scripts/test.sh` pass that covers each push to `main` (`docs/howto.md`, "Guards")
  is the check.

## Where things are

`state.md` ("Where things are") lists the main docs and what each holds. Read before the work it
covers:

- `docs/plan.md` (the step's own section) before a step; `docs/how-it-works.md` before a step that
  touches code you haven't read. `/next-step` lists the reading by kind of step.
- `docs/howto.md`: before testing, checking it works, or extending the project in a way it
  documents.
<!-- template:end rules -->

<!-- Everything below is this project's own: /update-from-template never changes it. -->

## Architecture (fixed)

Fixed means a session doesn't change it without the owner's OK. One Swift package, four modules.
Each may import only the modules above it in this table. Several movements in one app, each a
**calibre** in Movement (owner, 2026-12-05: changes the earlier one-movement architecture; the
calibre code was built in step 6d; a second calibre and the Movement menu wait in `docs/ideas.md`).

| Module | Folder | Rules |
|---|---|---|
| Movement | `Sources/Movement/` | Each calibre as numbers: part specs (tooth counts, positions, sizes) and the pose of every part at a given moment. Calibres share the engine (ratios, mesh phasing, escapement solving) and differ only in data. Plain Swift: no Metal, AppKit or SwiftUI. Never reads the system clock: time is an input. The single source of truth for what turns and how fast. |
| Geometry | `Sources/Geometry/` | Turns Movement's specs into triangle meshes (gear teeth, plates, screws, hands). No Metal, no UI. Meshes are built once, not per frame. |
| Renderer | `Sources/Renderer/` | Metal (and MetalFX): GPU buffers, shaders, materials, lighting, drawing a frame, rendering offscreen to an image. Knows meshes, transforms and materials, not watch parts. |
| App | `Sources/LepineApp/` | The window, camera input, the clock, the Movement menu (once there is a second calibre), and the `--render` command. Connects the other three; holds no watch logic of its own. |

- Platform: macOS 27 or later, Apple silicon M3 or later, so hardware ray tracing may be used
  freely (no fallback for M1/M2). The renderer uses the Metal 3 API (`MTLCommandQueue`,
  `MTLCommandBuffer`), not Metal 4's `MTL4` types: it is better documented, and Metal 4 adds no
  visible quality for a scene this small. Swift 6 language mode with strict concurrency.
- No third-party dependencies without the owner's OK. Apple frameworks only.
- Units: millimeters for lengths, radians for angles, seconds for time. The movement's main-plate
  center is the origin; +Z points from the dial side towards the back (bridge side).
- Every moving part's angle is computed from the time through the gear train, never integrated
  frame by frame, so the time shown can't drift.
- Outside material: see `ASSETS.md`. CAD models from GrabCAD stay in `reference/` (ignored by git)
  and are used only to take measurements; never commit them or files derived from their meshes.

## Exposure

Where the project meets the outside world. A new entry needs the owner's OK ("New exposure is the
owner's call", above).

- **Control channel** (recommended, owner OK'd, 2026-12-21): only with `--control`, off by default. A
  local socket file that only the owner's account can open, not a network port; Apple's own
  socket calls. It can change settings and write images and movies to any path the account can
  write to ([control-channel.md](docs/features/control-channel.md)).

## Notes on the shared rules

- **No CI (owner, 2026-12-05).** Why: "Testing in this project".

## Code style for this project

- Swift: Apple's API design guidelines for naming. Watch parts use their horological names
  (`escapeWheel`, `palletFork`, `balanceWheel`, `cannonPinion`), with the term defined in
  `docs/how-it-works.md` the first time it appears.
- Measured numbers carry a comment saying where they came from ("measured from the GrabCAD
  STEP model", "ETA 6497 technical data"), so a later session can re-check them.
- US spelling in user-facing text, docs and identifiers ("color", "center", "license").
  One exception: "calibre", the watch trade's usual word, in text, identifiers and the
  `--calibre` option (owner, 2026-12-05).

## Testing in this project

- Tests use Swift Testing (`import Testing`), not XCTest.
- No CI (owner, 2026-12-05): GitHub's Macs are slow, virtual and have no real GPU, so CI ran only
  part of the tests (`--no-gpu`) and made each step wait for it. CI ran from step 6b-2 until then.

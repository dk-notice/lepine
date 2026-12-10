# How to check, measure and extend

## Build and run

Needs Xcode 27 with its Metal toolchain (see the README's requirements). From the repository root:

```
swift run Lepine                                         # build and open the window
swift run Lepine --render frame.png                      # one frame to a PNG, no window
swift run Lepine --render frame.png --size 640x400
swift run Lepine --render frame.png --view dial          # from the dial side
swift run Lepine --render frame.png --dial none          # dial: ring (default), full or none
swift run Lepine --render frame.png --frame off          # without the plates, bridges, jewels and screws
swift run Lepine --render frame.png --ray-tracing off    # no ray tracing, ambient occlusion (Lighting → Ray Tracing off); prints GPU time
swift run Lepine --render frame.png --ray-tracing off --ambient-occlusion off  # no ambient occlusion (add --lamp-shadows off for the plain studio light)
swift run Lepine --render frame.png --ray-tracing window # as the window draws it at one path a pixel; prints GPU time per frame
swift run Lepine --render frame.png --ray-tracing window --denoiser metalFX  # or accumulation, none
swift run Lepine --render frame.png --samples 64         # fewer ray-traced samples a pixel (default 256)
swift run Lepine --render frame.png --reflections off    # ray-traced shadows alone (Lighting → Ray Tracing → Shadows)
swift run Lepine --render frame.png --lamp-shadows off   # without the lamps' shadows (Lighting → Lamp Shadows), with or without ray tracing
swift run Lepine --video clip.mp4 --duration 2 --speed 1/10  # a movie; any --render option (docs/features/video-export.md)
swift run Lepine --render frame.png --light-turn 90      # the studio turned 90° about the movement's axis (Lighting → Moving Light)
swift run Lepine --render frame.png --antialiasing off   # jagged edges (Image → Antialiasing off)
swift run Lepine --render frame.png --depth-of-field f/8 # a lens's blur (Image → Depth of Field)
swift run Lepine --control                               # take text commands over a socket (control-channel.md)
MTL_DEBUG_LAYER=1 swift run Lepine                       # with Metal API validation
swift build -c release                                   # an optimized build, run as below
.build/release/Lepine --render frame.png --time 10:08:30
```

`swift run` and `swift build` build into `.build/` (ignored by git); `scripts/test.sh` and `scripts/make-app.sh` build into `build/spm`.
For the owner to try a change: after the merge, on `main`, `swift build -c release`, then give the
command that runs the built app (`.build/release/Lepine …` with its full path), not `swift run`,
which makes them wait for a build (owner, 2026-12-04).
`swift run` starts a plain executable. `scripts/make-app.sh` builds optimized and wraps the
program as an ordinary Mac app, `build/Lepine.app` (open it with `open build/Lepine.app`), with
the bundle identifier `io.github.dk-notice.lepine`, the version from `AboutPanel.version` and
an icon it renders itself (`scripts/make-icon.swift`; the app page's "App bundle and icon"). Its menu settings are kept under that
identifier, apart from those of `swift run Lepine` (domain `Lepine`). `--render` doesn't create
folders.

## Releasing a version

A release is a version tag on `main` (`v1.0`, made at a batch's end) plus a GitHub Release with
a notarized app. Once per Mac: a "Developer ID Application" certificate in the keychain, and the
notary's login saved in the keychain as `lepine-notary`, best from an App Store Connect API key
(Users and Access → Integrations → Team Keys, Developer role):

```
xcrun notarytool store-credentials lepine-notary --key AuthKey_<id>.p8 --key-id <id> --issuer <issuer>
```

Without flags it asks instead, and also takes an Apple ID with an app-specific password. Nothing
is written in the repository. `NOTARY_PROFILE` names another profile, `IDENTITY` the
certificate when there are several. Then, for version 1.1:

1. `AboutPanel.version` already says the new version (the app takes it from the tag's source;
   the script doesn't compare the two).
2. Tag and push the tag first, so the release points at the commit that was built:
   `git tag v1.1 && git push origin v1.1`.
3. `scripts/make-release.sh v1.1` makes `build/release/Lepine-v1.1.zip`.
4. `gh release create v1.1 build/release/Lepine-v1.1.zip --title "Lepine 1.1" --notes-file <notes>`,
   the notes a short Markdown file: what's new, the requirements, how to install.

The script builds the tag, not the checkout, so it can run from `main` after later commits.
Notarizing takes a few minutes while Apple's service checks the upload. If Apple refuses it, the
script prints Apple's report and stops; the release zip only appears once the app is notarized,
stapled and accepted by `spctl` (macOS's own check of a downloaded app).

## Tests

Always `scripts/test.sh` (`CLAUDE.md`, "Testing"):

```
scripts/test.sh                                   # all tests
scripts/test.sh GoingTrainTests                                # one suite
scripts/test.sh GoingTrainTests/centerWheelTurnsOncePerHour    # one test
scripts/test.sh --debug GoingTrainTests                        # built without optimization
scripts/test.sh --validate RepeatedRenderTests                 # with Metal's validation
scripts/soak.sh 30 all                                         # 30 full runs, failures counted
```

Tests are built optimized: a full run takes about 30 seconds, build included (about five
minutes unoptimized, mostly the geometry tests). Tests run one at a time, because suites sharing the
GPU skew its pass times ([testing.md](testing.md#running-them)); close Lepine before a full run
for the same reason. A rebuild after a change takes about 24 s
optimized against 3 s unoptimized. Asserts stay on in both. When a test crashes, the script says
so and suggests `--debug`, whose crash report points at the exact line.

The argument is passed to `swift test --filter`, a regular expression matched against
`<Module>.<Suite>/<test>()`. On screen: the conditions line (`docs/testing.md`), each failed expectation and the summary line. Full output
in `build/test.log`; SwiftPM's build folder is `build/spm`. Exit code 0 only if the build
succeeded, at least one test ran and all passed.

Traps it guards against (details in the script's header): running from the wrong folder, a filter
that matches nothing being reported as success, mixed XCTest and Swift Testing summaries, build
output outside `build/`, GPU suites running at the same time, and two projects' GPU test runs at
once (a lock: [gpu-failures.md](features/gpu-failures.md)).

`scripts/test.sh --no-gpu` leaves out the suites listed in `scripts/gpu-tests.txt` (they need a
real GPU), for a machine without one; on the Mac, run plain `scripts/test.sh`. A new suite that
renders through Metal goes on that list. There is no CI: [testing.md](testing.md#no-ci).

## Writing a test

- Swift Testing (`import Testing`, `@Test`, `#expect`), not XCTest.
- Tests live in `Tests/<Module>Tests/`, one test target per module (`MovementTests`,
  `GeometryTests`, `RendererTests`, and `AppTests` for the App module, which reaches it with
  `@testable import LepineApp`). The window itself is checked by running it ("Checking it
  works"). One `@Suite` per concept, named after it (`GoingTrainTests`,
  `HandTests`).
- Test functions are named as a sentence in lowerCamelCase: `centerWheelTurnsOncePerHour`.
- Times in tests are fixed dates with an explicit time zone, never "now".
- Angles are compared with a tolerance (say 1e-9 radians for kinematics), never with `==`,
  except to show two moments give the very same pose (same beat count, so the same
  computation): `GoingTrainTests.trainStandsStillBetweenBeats`.
- Reference-image tests (`ReferenceImageTests`) render the app's scene offscreen at a fixed
  time, camera and size, and compare with a stored PNG in `Tests/AppTests/References/`: a pixel
  differs if a channel moves by more than 24, and at most 0.2% of pixels may differ. On a
  mismatch, the new image and a difference image (white where they differ) go to
  `build/reference-images/`. To approve a change: look at the new image, show it to the owner
  (`CLAUDE.md`, "Testing"), then copy it over the stored one. A new case with no stored image
  (or one of the wrong size) fails too, writing its first image there, with no difference image.
  When a step changes the scene, `scripts/render-references.sh` renders every case into
  `build/new-refs/` and says which no longer match (judged as the test judges them, by
  `scripts/compare-images.swift`); show those to the owner, then copy them into
  `References/`. Its list of cases must match `ReferenceImageTests.cases`.


<!-- template:start writing-a-test -->
- A test checks behavior a user would notice or a rule a later change could break silently. Name
  it as a sentence about that behavior.
- A test earns its place by guarding something a plausible change could break and no other test
  catches. Don't test what a reader can check by looking: wiring, constants, or a library's own
  behavior.
- Assert relations ("inside", "larger than", "changed", "unchanged after undo") rather than exact
  values we chose, so changing a default doesn't break tests that aren't about it.
- A bug fix comes with a test that fails before the fix.
- To prove a test catches a fault, commit the work first, then plant the fault, see the test fail,
  and undo it with `git checkout <file>`. Never `git checkout` a file with uncommitted edits: it
  throws them away.
- Where the project can be driven without its interface (`CLAUDE.md`, "Architecture"), test
  features through that route: it is the same path a user's action takes.
<!-- template:end writing-a-test -->

## Checking it works

Three ways. `--render` takes `--size`, `--time HH:MM:SS[.fff]`, `--view dial|back|back-flat`,
`--dial ring|full|none`, `--frame on|off` (`off` shows the train the bridges cover),
`--ray-tracing on|off|window`, `--denoiser accumulation|metalFX|none`, `--ambient-occlusion on|off`,
`--samples <count>`, `--reflections on|off`, `--lamp-shadows on|off`, `--light-turn <degrees>`,
`--finishes all|none|cotes,perlage,graining,bluing`,
`--antialiasing on|off` and `--depth-of-field off|f/16|f/8|f/4`; the
window turns
by dragging, pans by shift-dragging or right-dragging, and zooms by scrolling or pinching.
Desktop-control drags carry no Shift and can't use the right button, so a pan is tried by hand.

1. **Still frames:** render PNGs with the app's `--render` command at chosen times, from the back
   and the dial side, then look at them. This is the main check for anything visible: positions, hands
   showing the right time, materials. Use times that make mistakes obvious, such as 10:08:30
   (hands apart) and 12:00:00 (hands together). Stills average 256 samples a pixel; `--ray-tracing
   window` shows the window's real-time look with Performance → Ray Tracing Paths → One a Frame (one sample a
   pixel, cleaned up over 60 frames; Fill the GPU's count only in the window)
   and prints its GPU time per frame.
2. **The running app:** launch it and take screenshots a second or so apart (by hand, or with an
   automated desktop-control tool), which show that wheels turn and the hands keep time; dragging
   tests orbit and scrolling tests zoom. One window can be captured without desktop control:
   find its number with `CGWindowListCopyWindowInfo` (owner name "Lepine"), then
   `screencapture -x -o -l <number> build/window.png`. Sending keys with `osascript` is refused
   unless the terminal has accessibility permission. Desktop-control tools need the `.app`
   (`scripts/make-app.sh`, above): with it they read and press the menus, drag, scroll and
   capture the window, in the background. Open it from outside Claude Code's command sandbox,
   which stops the window drawing (it shows "Measuring…" and nothing else).
3. **The control channel:** open the app with `open build/Lepine.app --args --control` (from
   outside the sandbox, as above), then send lines with
   `nc -U "$(getconf DARWIN_USER_TEMP_DIR)lepine-control.sock"`: set any View option, move the
   camera, `screenshot <absolute path>` for the window's frame exactly as drawn, `stats` for
   frames per second, GPU time and the GPU's busy share, clock and watts, `frames <seconds>` for missed refreshes and how far poses
   missed the screen, `time` for the time the hands show, `record` and `still` for a settling
   time ([control-channel.md](features/control-channel.md)); `scripts/measure-performance.py`
   steps it through every mode for watts and pass times ([performance.md](features/performance.md)).
   No desktop control needed. After a
   crash, `open` may never start the app (macOS waits on its launch, seen once in step 11b);
   running `build/Lepine.app/Contents/MacOS/Lepine --control` in the background works. A
   sleeping display stops the window drawing mid-measurement: keep it awake with `caffeinate -d`
   while measuring. The settings
   it changes are the owner's own (the menus' and the next launch's): note them first
   (`defaults read io.github.dk-notice.lepine`) and set them back afterwards.

A movie (`--video`, [video-export.md](features/video-export.md)) shows motion without the window:
look at a few of its frames (`AVAssetImageGenerator`), then watch it.

Screenshots can't show smoothness or how the motion feels: that is judged by eye on the running
app. `frames` counts missed refreshes; keep the display awake while it runs (a sleeping display
shows every frame as not shown). View → Show Statistics shows frames per second, GPU time a
frame and the GPU's busy share, clock and watts; `--render --ray-tracing window` (or `off`) prints GPU time per frame.

## Reading by kind of step

<!-- This project's own list, read by /next-step on top of its general one: a kind of step and the
sections it should read first. Empty is fine. -->

<!-- template:start procedures -->
<!-- Shared by every project made from the template; /update-from-template replaces it. This
project's own steps for any procedure below go under "Project additions" at the end of this file;
a session doing a procedure reads both. -->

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
   table of finished steps (not for a `/light-step` session: it isn't a step). What was built and
   how it was tested go in the merge commit's message (start it "Step NN: …"). A count of things
   in the code ("51 settings") goes stale unseen: write one only where a test or
   `scripts/check-docs.py` holds it, or say what to count. In the plan, name the thing, not the
   number.
6. **One-off checks** leave nothing in the repository: a fault planted to prove a test catches it,
   a before/after comparison, a timing, a throwaway test. Each answers one question once. Give
   each one line under "How it was checked" on the feature page, saying what was done and what
   happened, ending "(one-off, step NN)"; the details go in the merge commit's message. Nobody can
   re-check such a line, so keep it to what was seen, and tell the fact-check agent to check only
   that the tests and files it names exist.
7. **Fact-check:** run `scripts/check-docs.py`, then a separate agent reads every changed doc
   against the code and lists what's wrong or missing; fix the real ones. (In the project this
   workflow came from, it found real errors in nearly every session.) A `/light-step` session skips
   the agent when only `tweaks.md`, `bugs.md`, `ideas.md` or `plan.md` changed.
8. **`state.md`:** rewrite it by the rules at its top.
9. **This project's own items**, if any: "Project additions" below.

## Checking a cleanup

A cleanup must not change behavior. Before starting, record what the code produces on the old
commit (stored reference outputs, a throwaway test that writes results to a file in a stable
form, e.g. JSON with sorted keys); record it twice and compare the two first: something can
change from run to run on unchanged code (an order taken from a dictionary, a timestamp), and
it is cheaper to find that before the cleanup. Then do the same on the new commit and compare
byte for byte. Delete
the throwaway test and record the check as a one-off ("Docs for a step", 6). A tidy-up that could
change a result's last digit is left alone, even where the code repeats itself.

Areas can be tidied in parallel, each on its own branch and worktree, if each owns one set of files
and touches no other: a change that needs another area's files is written down and made after the
merge.

## Undoing a step

For the owner, when a merged step turns out wrong and no session has the context. Every step is
one merge commit on `main`, so it can be undone as a unit.

- **Undo step 7:** find its merge with `git log --oneline --merges --grep "^Step 7:"` (sessions
  that aren't steps say "Bug: …", "Light: …" or "Template update: …"), then
  `git revert -m 1 <commit>`, run `scripts/test.sh`, and `git push`. This adds a new commit that
  reverses the step; nothing is erased.
- **Undo the undo:** find the revert with `git log --oneline --grep "Revert"`, then
  `git revert <that commit>` (no `-m 1`: it isn't a merge). Merging the old branch again does not
  bring the step back.
- **If the revert stops with a conflict,** a later step changed the same lines: run
  `git revert --abort` and ask a Claude session to undo it by hand.
- **Look at an earlier version:** commit or put aside any changes first, then `git checkout v1.1`
  (or any commit), build and try it, then `git checkout main` and build again. Looking changes
  nothing in git.
- **Abandon a step that was never merged:** first keep a way back: `git tag dropped/<branch>
  <branch>` and `git push origin dropped/<branch>`. Then `git checkout main` and
  `git branch -D <branch>`. Only the owner runs the `-D`; Claude never deletes an unmerged branch.
- Never `git reset --hard` or force-push on `main` once it's pushed: revert instead.

A later step that built on the undone one may break even when the revert goes through; the tests
will say so.

## Guards

Rules a script can check exactly are enforced by scripts, not left to a session's memory. The
hooks are in `.claude/settings.json` ("hooks", the template's); each script's header says what
it does in full.

| Script | When it runs | What it does |
|---|---|---|
| `scripts/guard.py` | Before every Bash command Claude runs | Blocks, with the reason and the fix: force-push, `git branch -D`, `--no-verify`, `scripts/test.sh` or `git merge` followed by `\|`, `&&`, `;` or a new line, a push to `main` without a pass on that commit, and the test tool run by hand (`TEST_TOOL`) |
| `scripts/test.sh` | By hand | A full passing run on a clean checkout writes the commit to `build/tests-passed`: the guard's push check reads it |
| `scripts/session-start.py` | When a session starts, resumes or is cleared | Reports whether `main` is behind, ahead of or diverged from GitHub, uncommitted changes, and the last CI run. Changes nothing |
| `scripts/check-tests.py` | CI, and `/next-step` before the merge | Fails when fewer tests are declared than on the base, or a test file gained a skip marker, unless `docs/testing.md` names it under "Removed with the owner's OK" |

- **The project's settings** are at the top of `scripts/guard.py` (`TEST_TOOL`) and
  `scripts/check-tests.py` (`TEST_FILES`, `TEST_PATTERN`, `SKIP_PATTERN`), set at step 0; the
  logic below them is shared text.
- **A block that looks wrong:** `python3 scripts/guard.py --explain '<command>'` prints the
  verdict without running anything. If the guard is wrong, tell the owner; don't work around it.
- **Limits:** the guard reads the command as typed. It can't see commands built from variables
  or run inside another script, or git aliases. A guard script that crashes or is missing lets
  the command through with a note, rather than blocking every command. `check-tests.py` counts
  declarations: a test weakened from inside (an assertion deleted) is the review's to catch.

## Batch-end checks

Before tagging a batch (`docs/plan.md`, Part 2). Note what each found under "Batch-end checks" in
`docs/plan.md`.

### Is the part done?

At the end of a part (or a release), go through its "done when" list (`state.md`, or the part's
section of `docs/plan.md`) one condition at a time, and name for each the test that holds it or
the run that shows it, then run it. A condition with neither is a gap: fix it or raise it with
the owner before tagging.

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
   tests that would pass while the behavior is wrong. Not style, not naming.
3. Check every point against the code. Then sort them:
   - real and small: fix now, with a test where one fits, before the tag;
   - real and bigger: propose a step to the owner, or park it in `docs/ideas.md` with the reason;
   - not taken: add it to "Not taken" in `docs/ideas.md` with the reason, so it isn't raised
     again. Points already on that list are dropped without a note.
4. Say under "Batch-end checks" in `docs/plan.md` how many points came back and where each went.

### Trimming `state.md`

`state.md` is read in full by every session, so it should hold only the current batch, pointers,
and the rules a step must respect.

1. One fresh agent reads `state.md` against `docs/plan.md`, the feature pages and the code, and
   only *lists* (doesn't edit) three kinds of line: lines about finished batches, lines that repeat
   another doc (naming the doc), and lines that are no longer true (saying what is true now).
2. Check each one against the rules at the top of `state.md`. A line that holds something written
   nowhere else gets a home first, then is deleted; a pointer-style line moves to "Where things
   are". Rule sections ("Decisions that steer future work", "Owner decided") are never cut to save
   space: a rule there changes only when it is no longer true, and the owner is told.
3. Note under "Batch-end checks" in `docs/plan.md` the line count before and after, and where the
   moved lines went.

<!-- template:end procedures -->

### Project-specific checks

- **Metal validation:** run the app and the tests with Metal API validation on
  (`MTL_DEBUG_LAYER=1`) and fix every message it prints.
- **Assets:** nothing under `reference/` or derived from a CAD mesh is tracked by git
  (`git ls-files reference` prints nothing, and `git ls-files` shows no `.STEP`, `.STL`, `.SLDPRT`,
  `.3dm` or `.wrl` files), and `ASSETS.md` lists every outside source used so far.

## Project additions

Lepine's own steps for the shared procedures above.

### Undoing a step

- To look at an earlier version: `git checkout <commit>` (a merge commit from the log, or a tag
  such as `v1.0`), rebuild with `swift build -c release`, try
  `.build/release/Lepine`, then `git checkout main` and rebuild to come back.

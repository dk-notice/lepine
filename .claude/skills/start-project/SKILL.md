---
name: start-project
description: Turn this template into a real project (step 0) - interview the owner about what they want to build, fill in CLAUDE.md's architecture and style, set up the test script, write the first part of docs/plan.md and seed state.md, then commit. Use when the owner types /start-project, or when TEMPLATE.md still exists at the start of a session.
---

# Start project (step 0)

This repository was made from a template. Step 0 replaces its placeholders (marked
`<!-- step 0 … -->` or `<Project>`) with this project's answers. Nothing else is built in this
session. The owner decides what; Claude proposes how.

## 1. Read

`TEMPLATE.md`, `CLAUDE.md`, `.claude/skills/next-step/SKILL.md`, `state.md`, `docs/plan.md`,
`docs/howto.md`. These are the workflow you're setting up; keep its rules, fill in its blanks.
If the owner pointed at existing code or another repository to start from, read it too.

## 2. Interview

Ask in plain language, a few questions at a time (use the question tool if there is one). Don't
ask what you can propose yourself: offer a recommendation and let the owner correct it.

- **What:** what it is, who uses it, what a first useful version does.
- **"Done" for Part 1, in writing:** a short list the owner agrees to, so Part 1 has an end. If
  the owner doesn't give one, propose it. It goes in `state.md` with the date.
- **Where it runs:** platform, language, how it's launched, the OS version, and the hardware
  (the owner's machine and the oldest one to support). Hardware can settle a design question
  (a GPU feature, memory, speed). Any hard constraints (no dependencies, offline).
- **Outside material:** models, images, data, fonts or code from elsewhere. For each: where it
  comes from and its licence, checked before anything is committed. Material that can't be
  redistributed under the project's licence is fetched by a script, not committed; code under a
  licence that doesn't fit (e.g. GPL in an MIT project) is a source of ideas only. Record sources
  and licences in an `ASSETS.md` (or similar) at step 0.
- **How the owner checks results:** running an app, reading output files, a web page, an API.
  This decides "Checking it works".
- **Preferences** the owner already has: spelling of user-facing text, licence, public or private
  repository, how often to push.

## 3. Propose, then stop

In plain language, briefly:

- **Architecture:** the layers or modules and the one rule that keeps each apart, as the table in
  `CLAUDE.md` expects. Keep it small: a structure that can grow, not one built for a future that
  may not come.
- **Recommended changes to the brief**, each with a one-line reason, or "None". Challenge the
  brief as `/next-step` challenges a step: a part of it that won't work as stated, or a simpler
  way to the same result.
- **Testing:** the test tool, what `scripts/test.sh` will wrap, and what it guards against.
- **Checking it works:** how Claude will use the result the way a user would (computer use on a
  desktop app, a browser on a web page, running a command and reading its output).
- **Part 1 of the plan:** steps 1…N, each ending in something the owner can see or try. Step 1 is
  usually a skeleton that builds, runs and has one passing test.
- **Tools:** which MCP servers in `.claude/settings.json`'s deny list to keep denied, and any to
  add.

**Stop and wait for the owner's OK.**

## 4. Fill in

On a branch `step-0`:

- `CLAUDE.md`: the title, the description, the Architecture section, language-specific code style,
  and anything in "Testing" that the chosen tool changes. Remove every `<!-- step 0 -->` comment.
- `scripts/test.sh`: replace the stub with the real wrapper. Its header says how to run all, one
  group and one test, and what traps it guards against. Short summary on screen, full log in
  `build/test.log`, exit code 0 only when every test passed. Make it executable.
- `docs/howto.md`: fill in "Build and run", "Tests", "Writing a test" and "Checking it works".
  Add project-specific batch-end checks if any (e.g. a validation run, a dependency audit).
- `docs/plan.md`: Part 1 as agreed. `docs/how-it-works.md`: the folders and terms as far as they
  exist. `docs/testing.md`: what will be tested.
- `README.md`: what it is, how to build and run (even if "not yet").
- `state.md`: rewrite "Now", the project decisions (with today's date and "owner"), Part 1's
  "done" list, "Owner's direction", "Machine setup".
- `ASSETS.md` if the project uses outside material: each item's source, licence and whether it's
  committed or fetched.
- `.gitignore` for the language and tools chosen. `.claude/settings.json` as agreed.
- `scripts/check-docs.py`: if the project has a natural extra check (test names named in docs
  exist, a count in a doc matches the code), add it now or note it in `docs/tweaks.md`.
- Delete `TEMPLATE.md`. Keep `.claude/skills/start-project/` only if the owner wants it; it does
  nothing once the template is set up.

## 5. Finish

- Run `scripts/check-docs.py` and fix what it finds.
- Commit, merge into `main` with `git merge --no-ff step-0 -m "Step 0: project set up from template"`
  (as a command on its own, result read before going on), push, delete the branch.
- Tell the owner what was set up and that the next session starts with `/next-step` (step 1).
- Don't start step 1 unasked.

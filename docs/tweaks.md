# Tweaks

<!-- template:start intro -->
Tiny changes noticed while using or reading the project: a default, a label, a range, a stale
comment. They are done together in a `/light-step` session. An entry says what was seen, where and when, and what to do. A finished tweak is deleted from here in the
commit that makes it. Bugs are in [bugs.md](bugs.md); bigger ideas in [ideas.md](ideas.md).
<!-- template:end intro -->

- **The escape arbor's angle reaches the scene unreduced** (seen 2026-12-06, step 12-1): about
  −1281 radians from the escapement, cancelled by the escape wheel's `mountingAngle` of about
  +1281.8, so `MovementScene` turns the escape pinion and arbor in single precision up to 6e-5
  radians off (why `MovementSceneTests` allows 1e-4). Reduce the angle and the mounting angle
  modulo 2π in Movement, then tighten the test to 1e-5. Changes edge pixels slightly: do it in a
  step that re-makes the reference images.
- **`scripts/render-references.sh` says renders repeat exactly** (seen 2026-12-06, step 12-1):
  studio-lit ones do, but ray-traced ones differ by a few pixels (up to about 20 of 256,000 at
  640 × 400) from run to run. Correct its header.
- **The tracer's not-clear test in `throughClearPart` is written out** (step 12-1) rather than
  calling `isClear`, to keep the pictures unchanged: switch it to `isClear` when v1.2 changes the
  ray-traced pictures anyway.
- **The window forgets its size when the window's contents change type** (seen 2026-12-07, step
  13c): macOS saves the frame under a name SwiftUI builds from the view's full type
  (`NSWindow Frame SwiftUI.WindowGroup<…>` in the app's defaults), so adding a modifier (step 13c's
  window title, step 10's `.onReceive`) opens the next launch at the default size. Give the
  window a fixed frame name (a `WindowGroup` id, or `setFrameAutosaveName` on the `NSWindow`)
  and check the size survives a rebuild with a changed view.

- **`LampShadowTests` and `ScaledRayTracingTests` aren't in `scripts/gpu-tests.txt`** (seen
  2026-12-07, steps 13b-1 and 15): they ray-trace through Metal, so `scripts/test.sh --no-gpu` would run them on a machine without a
  GPU and fail. Add them with a comment, as the other GPU suites.
- **`scripts/test.sh` doesn't say where a full run's time goes** (template update, 2026-12-11):
  end a full run with its total time and its slowest suites, and warn (not fail) above a time
  budget agreed with the owner (`docs/howto.md`, "Tests still lean").
- **Compiler warnings don't fail a test run** (template update, 2026-12-21): the template now suggests
  static checks as errors in `scripts/test.sh`, e.g. `-Xswiftc -warnings-as-errors`. First fix
  what a clean build warns about (2026-12-21): `MovieWriter.swift` (`expectsMediaDataInRealTime`
  deprecated in macOS 27), `FrameHistory.swift` (an unneeded `nonisolated(unsafe)`),
  `FrameStatisticsTests.swift` (main-actor calls from a nonisolated test) and
  `RayTracingTests.swift` (a non-Sendable `RenderScene` captured in a closure).
- **A build can fail with "unable to spawn process … MetalToolchain … metal"** (seen 2026-12-21):
  macOS had mounted the Metal compiler under a new folder name, and `build/spm` remembered the old
  one. Moving `build/spm` away and building again fixed it. Have `scripts/test.sh` recognize the
  message and say so.
- **Docs written under older rules** (measured 2026-12-21, after the template update): 25 feature pages
  still have "How it was checked" and "Not checked" (1,241 of 5,360 lines; most in `ray-tracing.md`):
  move the test names into "Files" and what is still unverified into "Known limits", then delete both
  sections. `docs/testing.md`, "What each area's tests cover" (nearly 200 lines): cut to a few lines a
  suite, what it covers and what it doesn't. `state.md`, "Rules a step in any area can break"
  (167 lines): rules for one feature could move to its page, but ask the owner first, and keep any
  that no test guards.

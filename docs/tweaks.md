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

- **`LampShadowTests` isn't in `scripts/gpu-tests.txt`** (seen 2026-12-07, step 13b-1): it
  ray-traces through Metal, so `scripts/test.sh --no-gpu` would run it on a machine without a
  GPU and fail. Add it with a comment, as the other GPU suites.
- **Cast shadows without ray tracing are too dark** (owner, 2026-12-07, after trying step
  13b-1: "Could we make the shadows much more subtle?"). Advice given: add a shadow strength, the
  share of a light's blocked light taken away (now all of it), and pick it from close-ups at 25%,
  40% and 60%; edges and directions stay. Physically the softbox's shadows are this deep (it gives
  over half a dial-facing surface's light), but the ray-traced picture's are fainter, so a lower
  strength also brings the two pictures closer. `ShadowMapTests`' darkness bounds move with it.

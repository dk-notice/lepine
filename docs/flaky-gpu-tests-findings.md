# Flaky GPU tests: findings so far (2026-12-06, branch fix-flaky-gpu-tests, paused: Mac on battery)

Branch has uncommitted temporary MEASURE prints in LiveRayTracingTests, PassTimerTests,
RubyRefractionTests (to be removed; the added #expect messages with values can stay).
Repeat script: scratchpad loop.sh (re-create if gone: runs scripts/test.sh N times, greps MEASURE / issues).

1. Baseline, 30 full runs on power, no outside load: 5/30 failed, all
   PassTimerTests.aRenderPassIsTimedByItsStages (tone mapping 35–650 µs vs ~9 µs normal).
   All picture values bit-identical in 30/30 runs (ruby 1.3243, twoRings 0.0, shadows accum 3.0326,
   metalFX 4.1364).
2. 30 full runs with outside GPU load (Lepine --render 2048 spp 2560x1600 in a loop):
   6/30 failed. PassTimer 5x; one run lost frames to "victim of GPU error/recovery"; one run had a
   GPU hang in DepthOfFieldTests (and victims). Picture values changed slightly WITHOUT any error in
   2 runs (shadows accum 3.20 / raw 71.58; twoRings 0.0084) and once with a recovery (3.84).
   => picture flakiness needs outside GPU load (e.g. the app left open: Fill the GPU by default).
3. --no-parallel, 20 runs (part on battery, stopped early): 0 PassTimer failures, tone mapping
   7–13 µs; pictures bit-identical. Run 1 had a GPU hang in BadPathTests (the separate hangs bug).
Next: repeat (3) cleanly on power; decide fix: serialize GPU suites (cross-module) vs --no-parallel
(cost: ~20 s vs ~14–17 s a full run); for pictures, test.sh warns/refuses when Lepine is running.

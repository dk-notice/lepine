# Performance

## What it does

This page records what the window costs in each mode, at each frame rate, on a MacBook Pro with
an M4 Max (40-core GPU, macOS 27.0, on AC power), full screen at 4112 × 2580 pixels, from View →
Reset View's camera, with the watch running. It gives GPU power in watts, the GPU's clock and
idle time, each pass's GPU time, and how fast the ray-traced grain settles after the camera
moves. `scripts/measure-performance.py` repeats every measurement, so a later step (14b) can
compare before and after. It also says how Performance → Ray Tracing Paths → Fill the GPU (step 12b)
finds the paths a pixel that fit, and what it costs.

In short:

- **The default (ray-traced, accumulation, 120 fps) keeps up full screen, but only just, and
  draws about 43 W on the GPU.** The GPU is never idle (0.1%) and runs at its top clock, 1578 MHz.
  At 60 fps the same picture takes 8–12 W, and at 30 fps 3 W.
- **The GPU time rises as the frame rate falls because macOS lowers the GPU's clock.** The
  ray-tracing pass took 3.60 ms at 1578 MHz (120 fps) and 5.96 ms at 925 MHz (30 fps). Scaling by
  the clock alone, 3.60 × 1578 ÷ 925 gives 6.14 ms.
- **MetalFX's denoiser can't keep up full screen:** 28 fps at any chosen rate, at 52–55 W.
- **Settling takes a number of frames, not a number of samples:** about 45 frames to come within
  2.5 levels of a clean still, whether each frame traces 1, 2 or 4 paths a pixel. So it is fastest
  in seconds at 120 fps (0.4 s), slowest at 30 (1.4 s).
- **Heat changed little:** thermal pressure stayed "Nominal" through every run, including two
  minutes at 52–57 W.
- **Fill the GPU (the default since step 12b) settled on 1 path a pixel at 120 fps, 3 at 60 and
  8 at 30 in step 12b, before lamp shadows**, full screen with the whole movement, drawing 41–45 W at every rate, with 2 missed
  refreshes in 15 s at 120 fps and none at 60 or 30. With the frame and dial hidden (less to trace) it reached 11 paths at 60 fps.
- **Lamp shadows (step 13a, on by default) cost about 2 ms a frame full screen,** so at 120 fps
  full screen the window misses about 1 refresh in 8; at 60 and 30 it holds. The tables below
  were measured before step 13a, without them (as Lighting → Lamp Shadows off gives).
- **Cast shadows without ray tracing (step 13b-1, on by default) cost about 1.2 ms a frame full
  screen** at 120 fps with ambient occlusion: `shadow-maps` 0.34 ms and `studio-light` 1.31
  against 0.48 ms; no refresh missed in 10 s ([Cast shadows](cast-shadows.md)). The ambient
  occlusion and plain studio light rows below were measured without them; since step 13b-1
  `scripts/measure-performance.py` sets Lamp Shadows on.
- **GTAO (step 13b-2) replaced SAO**, whose estimate and blur took 0.56 ms against GTAO's
  0.92–1.10 ms at 2560 × 1600 and 120 fps on an M4 Max ([Ambient occlusion](ambient-occlusion.md)).
  The ambient occlusion rows below were measured with SAO.
- **With every effect on (after step 13b-2), ray tracing draws 10 to 30 times the GPU power of
  the picture without it:** 32–51 W with Fill the GPU, 4–48 W at one path a pixel, against
  1–5 W with ambient occlusion and cast shadows; Fill the GPU now settles on 1, 2 and 4 paths
  at 120, 60 and 30 fps. See "Ray tracing on and off, every effect on" below.

## How to use it

Measure with the app open, full screen, and nothing touching the mouse or trackpad (a drag turns
the camera and spoils the runs after it):

```
open build/Lepine.app --args --control
caffeinate -d &                                   # a sleeping display shows every frame "not shown"
sudo powermetrics -i 1000 --samplers gpu_power,cpu_power,thermal -o build/powermetrics.txt   # another terminal
scripts/measure-performance.py --powermetrics build/powermetrics.txt          # every mode: ~7 minutes
scripts/measure-performance.py --soak 120 --powermetrics build/powermetrics.txt   # the heaviest mode
scripts/measure-performance.py --settling build/settle                        # settling: ~6 minutes
scripts/measure-performance.py --only "MetalFX @60" ...                       # one run again
```

For a quick look without `sudo`, View → Show Statistics (or `stats`) gives the GPU's busy share,
clock and watts since step 14a-3 ([app-and-render.md](app-and-render.md), "Statistics overlay");
`powermetrics` stays the reference here, and is the only source of CPU watts.

Wait for `Password:` before typing into the `powermetrics` terminal. The script changes the
app's View settings, which are kept for the next launch: `defaults export
io.github.dk-notice.lepine <file>` first, `defaults import` afterwards. While `--settling` runs
the watch stands still on purpose.

A row of the output:

```
  ray-traced, accumulation @120                paths    1 fps  119.7 missed    4 not-shown    0 gpu-ms   7.43 slowest  10.54 | gpu  42.3 W cpu   0.1 W clock  1578 MHz idle   0.1% pressure Nominal (13 s)
    19:12:46–19:13:01 thermal nominal passes instances 0.36 surfaces 1.41 ray-tracing 3.60 accumulation 0.98 antialiasing 1.07 tone-mapping 0.28
```

A row starting with `!` had frames not shown (the window covered), frames that failed on the
GPU, or ray-traced paths dropped (`failed` and `bad-paths` in the `frames` reply): take it again.

## How it works

`scripts/measure-performance.py` talks to the window over the control channel
([control-channel.md](control-channel.md)). It first sets full screen and View → Reset View.
Each run then sets every View option to a known value (the defaults but one path a pixel, then
the run's own: Fill the GPU, or 2 or 4 samples; statistics off), waits 5 s (15 s for a fill run), and asks `frames 15`. `powermetrics` writes a sample a second to its file. The script averages
the samples whose whole second lies inside the run's 15 s. Its watts are the GPU's and the CPU's
own, not the whole Mac's. Its clock is the GPU's mean frequency while active. Its idle time is
the share of each second the GPU did nothing.

`--settling` holds the watch still, renders a 256-sample `still` of the view, turns the camera
0.3 rad away, waits 1 s, turns it back and records 120 frames on the same connection, then runs
`scripts/settling-time.swift` on them. A frame's distance is the mean difference per color
channel from the still, in 8-bit levels, over the movement's pixels.

The 2.5-level limit was chosen from the first settling runs. Accumulation's frames end 1.4–1.7
levels from the still after 120 frames, and MetalFX's stay at 4.0 (its softer picture). At 4
levels every mode "settled" within 9 to 44 frames, MetalFX included, so 4 told the modes apart
poorly. At 2 levels runs took up to 81 frames, too close to the floor. 2.5 sits above every
accumulation floor and below MetalFX's.

## Results

### Each mode at each frame rate

Full screen, 1 path a pixel, 15 s a run. GPU time a frame is `frames`' `gpu-ms`: each command
buffer's span, which counts time spent queued behind earlier frames, so it overstates the work
when the GPU can't keep up (MetalFX, 2 samples at 120 fps). Watts, clock and idle time are
`powermetrics`' means over the run.

| Mode | Rate | fps | Missed | GPU ms | GPU W | Clock MHz | Idle |
|---|---|---|---|---|---|---|---|
| Ray-traced, accumulation | 120 | 119.7 | 4 | 7.43 | 42.3 | 1578 | 0.1% |
| | 60 | 60.0 | 1 | 10.83 | 8.1 | 1011 | 30% |
| | 30 | 30.0 | 0 | 11.65 | 3.0 | 925 | 63% |
| Ray-traced, MetalFX | 120 | 27.9 | 1512 | 102.47 | 55.0 | 1578 | 0% |
| | 60 | 28.0 | 429 | 102.33 | 52.8 | 1578 | 0% |
| | 30 | 28.0 | 0 | 102.34 | 52.0 | 1578 | 0% |
| Ambient occlusion | 120 | 120.0 | 0 | 8.28 | 0.8 | 1500 | 64% |
| | 60 | 60.0 | 0 | 7.63 | 2.4 | 372 | 45% |
| | 30 | 30.0 | 0 | 7.64 | 1.2 | 365 | 75% |
| Plain studio light | 120 | 120.0 | 0 | 7.36 | 3.4 | 436 | 10% |
| | 60 | 60.0 | 0 | 6.42 | 1.3 | 347 | 55% |
| | 30 | 30.0 | 0 | 6.37 | 0.5 | 350 | 79% |

The CPU took 0.1–0.5 W in every run (1.0 W once, in the first run of a session), so the CPU is
not a factor. Thermal pressure ("Current pressure level") was Nominal in every second of every
run, and the app's `thermal` was `nominal`.

Pass times in the default mode (ms a frame): instances 0.36, surfaces 1.41, ray-tracing 3.60,
accumulation 0.98, antialiasing 1.07, tone-mapping 0.28. They add up to 7.70 ms of the 8.33 a
frame has at 120 fps, close to full, as the 0.1% idle time says. The sum is only an estimate: it
is more than `gpu-ms` (7.43), so passes must overlap a little on the GPU.

### More paths a pixel

Ray-traced with accumulation, full screen:

| Paths | Rate | fps | Missed | Ray-tracing pass ms | GPU W | Clock MHz | Idle |
|---|---|---|---|---|---|---|---|
| 1 | 120 | 119.7 | 4 | 3.60 | 42.3 | 1578 | 0.1% |
| 2 | 120 | 97.2 | 353 | 6.72 | 53.6 | 1578 | 0% |
| 4 | 120 | 60.3 | 1299 | 13.01 | 57.3 | 1578 | 0% |
| 1 | 60 | 60.0 | 1 | 5.46 | 8.1 | 1011 | 30% |
| 2 | 60 | 60.1 | 0 | 7.20 | 17.0 | 1440 | 29% |
| 4 | 60 | 60.0 | 1 | 13.02 | 59.2 | 1578 | 0% |
| 1 | 30 | 30.0 | 0 | 5.96 | 3.0 | 925 | 63% |
| 2 | 30 | 29.9 | 0 | 6.79 | 8.9 | 1530 | 66% |
| 4 | 30 | 30.0 | 0 | 12.93 | 23.4 | 1559 | 43% |

At the top clock a path a pixel costs about 3.2 ms full screen (3.60, 6.72, 13.01 ms for 1, 2
and 4). At 60 and 30 fps the other passes hardly change with the paths. At 120 fps, where the
GPU can't keep up with 2 or 4, the instances and surfaces passes also take longer (0.36 → 2.26
and 1.41 → 2.68 ms at 4 paths); a guess: they wait on the GPU behind the frame before. On this
Mac, full screen:

- **120 fps:** no room for a second path.
- **60 fps:** room for 2 paths at 17 W, while 4 fill the GPU at 59 W.
- **30 fps:** room for 4 paths at 23 W.

### Filling the GPU

Step 12b, full screen, from View → Reset View, 15 s runs (13 s of `powermetrics`), each after
15 s for the budget to climb (5 s for One a Frame). One a Frame is the same as the 1-path rows above, measured again
in the same session:

| Ray Tracing Paths | Rate | Paths | fps | Missed | GPU ms | GPU W | Clock MHz | Idle |
|---|---|---|---|---|---|---|---|---|
| One a Frame | 120 | 1 | 118.4 | 25 | 7.71 | 44.3 | 1577 | 2.4% |
| | 60 | 1 | 60.0 | 1 | 11.02 | 7.8 | 990 | 28% |
| | 30 | 1 | 30.0 | 0 | 11.91 | 2.9 | 915 | 63% |
| Fill the GPU | 120 | 1 | 119.9 | 2 | 8.19 | 45.0 | 1578 | 0.6% |
| | 60 | 3 | 60.0 | 0 | 13.80 | 44.1 | 1565 | 5.2% |
| | 30 | 8 | 30.0 | 0 | 29.64 | 41.0 | 1568 | 4.6% |

The path count held through each run. The ray-tracing pass took 3.66 ms at 1 path, 9.98 at 3
and 25.82 at 8: about 3.2 ms a path, as in step 11b-2. Settling after a camera move (as below,
same session):

| Ray Tracing Paths | Rate | Paths | Settled at frame | Floor (frame 119) |
|---|---|---|---|---|
| One a Frame | 120 | 1 | 57 (0.47 s) | 1.73 levels |
| | 60 | 1 | 53 (0.88 s) | 1.72 |
| | 30 | 1 | 43 (1.43 s) | 1.71 |
| Fill the GPU | 120 | 1 | 55 (0.46 s) | 1.71 |
| | 60 | 3 | 47 (0.78 s) | 1.49 |
| | 30 | 8 | 36 (1.20 s) | 1.34 |

So at 60 and 30 fps Fill the GPU leaves less grain (1.49 and 1.34 levels against 1.7) and
settles a little sooner, for 41–44 W where one path took 3–8 W. At 120 fps on this Mac it
changes nothing: one path already fills the frame.

How much fits depends on what is on screen: with the frame and dial hidden (the bare train,
mostly background), a path cost about 0.9 ms and Fill the GPU reached 11 paths at 60 fps
(10.4 ms of ray tracing).

### Why the GPU time rises as the frame rate falls

With less to do in each second, macOS runs the GPU at a lower clock, and each pass takes longer
in proportion. Ray-traced with accumulation, the clock went 1578 → 1011 → 925 MHz at 120, 60 and
30 fps, and the ray-tracing pass 3.60 → 5.46 → 5.96 ms. Clock × time gives 5.68, 5.52 and
5.51 million GPU cycles: roughly the same work done at a lower clock. The power falls much faster
than the clock: 42.3 W at 1578 MHz, 8.1 W at 1011 and 3.0 W at 925. A GPU's power grows faster
than its clock because a higher clock needs a higher voltage (general knowledge of chips, not
measured here).

The same run's clock differs from session to session in the light modes: the plain studio light
at 120 fps ran once at 1504 MHz with 66% idle (1.0 W) and once at 436 MHz with 10% idle (3.4 W).
Both met every refresh, so macOS's choice between them doesn't show on screen.

### Settling after a camera move

After a 0.3 rad turn and back, with the watch stopped: the first frame at which every later
frame stays within 2.5 levels of a 256-sample still, and that in seconds at the chosen rate.

| Mode | Paths | 120 fps | 60 fps | 30 fps | Floor (frame 119) |
|---|---|---|---|---|---|
| Accumulation | 1 | 48 (0.40 s) | 52 (0.87 s) | 43 (1.43 s) | 1.71–1.72 levels |
| Accumulation | 2 | 49 (0.41 s) | 47 (0.78 s) | 40 (1.33 s) | 1.52–1.56 |
| Accumulation | 4 | 44 (0.37 s) | 46 (0.77 s) | 37 (1.23 s) | 1.41–1.44 |
| MetalFX | 1 | never | never | never | 3.96 |
| Ambient occlusion, plain | – | frame 0 | frame 0 | frame 0 | 0.5–0.7 |

- **Frame 0 was already only 4.9–6.0 levels from the still.** The accumulation reprojects its
  history after a move rather than starting again, so the picture is never raw grain.
- **More paths a frame lower the floor but hardly shorten the settling.** The likely reason, not
  tested: the running mean holds at most 32 frames (`TemporalAccumulation.maxFrames`), so old
  history fades at a fixed rate per frame, whatever each frame adds. (Measured before step
  14b-2; since, still pixels go on to average up to 1,024 frames, so the floor would be lower:
  not re-measured.)
- **MetalFX's frames plateau at 4.0 levels:** its picture is softer than the still. Its seconds
  would also be wrong, since it runs at 28 fps whatever the chosen rate.
- **The modes without ray tracing have no grain:** their still is studio-lit too, so frame 0 is
  already within 0.7.

### Lamp shadows

Step 13a, M4 Max, from View → Reset View at 10:08:30, one path a pixel. Offscreen
(`--render --ray-tracing window`, mean GPU time per frame, the lowest of several runs):

| Size | Without lamp shadows | With them |
|---|---|---|
| 2560 × 1600 | 3.38 ms | 4.10 ms |
| 4112 × 2580 (full screen) | 7.25 ms | 9.40 ms |

The window full screen (4112 × 2580), `frames 15` at 120 fps: with them 1,642 frames, 201
missed refreshes, ray-tracing pass 5.82 ms; without, 1,882 frames, 3 missed, 4.18 ms. At 60 fps,
`frames 60`: 2 missed either way (ray-tracing pass 6.71 against 6.17 ms, at the lower clock).
With the lamps' work skipped but the shader as built, 3.51 ms at 2560 × 1600: the larger kernel
alone costs about 0.13 ms.

### Ray tracing on and off, every effect on

After step 13b-2 (2026-12-07), full screen (4112 × 2580), `scripts/measure-performance.py
--powermetrics` with `--only "ambient occlusion"` and `--only "ray-traced, accumulation"`: the
defaults (antialiasing, finishes, lamp shadows; without ray tracing, GTAO and the cast shadows),
15 s a run, GPU power from `powermetrics`. Thermal pressure stayed "Nominal".

| Rate | Ray tracing off | Ray-traced, 1 path a pixel | Ray-traced, Fill the GPU |
|---|---|---|---|
| 120 | 119.7 fps, 6 missed; 5.4 W at 1100 MHz, idle 27% | 106.5 fps, 207 missed; 48.4 W at 1578 MHz, idle 0% | 1 path, 106.4 fps, 209 missed; 50.6 W |
| 60 | 60.0 fps, 0 missed; 2.8 W at 445 MHz, idle 26% | 60.0 fps, 2 missed; 12.8 W at 1348 MHz, idle 32% | 2 paths, 60.0 fps, 1 missed; 47.0 W |
| 30 | 30.0 fps, 1 missed; 1.1 W at 613 MHz, idle 71% | 30.0 fps, 0 missed; 4.2 W at 1147 MHz, idle 62% | 4 paths, 28.8 fps, 21 missed; 32.4 W |

- Fill the GPU settles on fewer paths than in step 12b (1, 3 and 8) because of lamp shadows
  (step 13a), and at 30 fps it missed 21 refreshes in 15 s at 4 paths.
- Fixed 2 and 4 paths a pixel, same runs: 2 paths 66.8 fps at 120 (51.1 W), held 60 (46.4 W) and
  30 (20.4 W); 4 paths 38.6 fps at 120 and 38.7 at 60 (48.6 and 49.0 W), 29.5 fps at 30 (33.6 W).
- Without ray tracing the passes at 120 fps took: shadow maps 0.60 ms, occlusion depths 0.24,
  occlusion 0.92, studio light 1.92, antialiasing 1.41, tone mapping 0.46 (7.09 ms a frame in
  all). At lower rates the GPU's clock drops and each pass takes longer, as in "Why the GPU time
  rises as the frame rate falls".

### On an M4 Pro

The owner's Mac mini, an M4 Pro, with a 5K display, ran v1.1 by eye and View → Show
Statistics (owner, 2026-12-07; not `scripts/measure-performance.py`):

| Window | Pixels | Rate | Fill the GPU paths | GPU ms |
|---|---|---|---|---|
| 1280 × 800 points | about 4 million | 30 | 16 (the cap) | about 26, slowest about 30 |
| Full screen, scaled mode | 6144 × 3456, about 21 million | 30 | 1 | about 30 (90% of the frame) |

Full screen there, 60 and 120 fps can't hold even at one path a pixel: the reason for Performance →
Resolution Scaling (step 14a, [resolution-scaling.md](resolution-scaling.md)), not yet tried on
that Mac.

## How Fill the GPU decides

`PathBudget` (App module) gets each frame's GPU time (`FrameTiming.gpuTime`) and judges half a
second of frames at a time:

- mean under 80% of the time between frames: one more path (up to 16);
- mean over 92%, or two or more frames longer than the time between frames: one fewer, and
  the count that ran long isn't tried again for 30 s (at one path it just holds);
- a frame that failed on the GPU: back to one path for 30 s, a hold that a new rate or size,
  or ray tracing switched off and on, doesn't lift (`PathBudget.restart`).

After each change it waits half a second before judging again, so the frames traced with the
old count have arrived and macOS has moved the GPU's clock. It climbs a path at a time rather
than working out how many fit from one frame's times, because macOS slows the clock when the
GPU has time to spare (below): at 60 fps one path's 5.46 ms at 1011 MHz (step 11b-2) would predict room for
far fewer paths than the 3 that fit at the top clock. A new frame rate or window size (any change of a pixel) starts
again from one path, and so does a frame that isn't ray-traced: turning ray tracing off and on
climbs from one again. While Performance → Resolution Scaling → Dynamic traces a smaller picture, the
paths stay at one: paths go before pixels ([resolution-scaling.md](resolution-scaling.md)); with
50% or 33% the budget judges at the traced size. Performance → Ray Tracing Paths → One a Frame, or `set samples <n>` over the
control channel, sets the count instead.

## Files

- `scripts/measure-performance.py`: the runs, the `powermetrics` averaging, `--soak` and
  `--settling`; the "fill" runs measure Fill the GPU, the others one path or a fixed count.
- `Sources/LepineApp/PathBudget.swift`: how Fill the GPU finds the paths (step 12b), used by
  `WindowRenderer` in `MovementView.swift`.
- `scripts/settling-time.swift`: a recording against a still (limit 2.5 levels unless given).
- The control channel's measuring commands: [control-channel.md](control-channel.md),
  "Measuring".

## How it was checked

- **Pass times against Instruments:** a 5 s Metal System Trace (`xcrun xctrace record --template
  'Metal System Trace' --attach Lepine`) of the default mode, its `metal-gpu-intervals` table
  grouped by encoder label. Per frame, trace against `frames`: ray tracing 3.59 / 3.58 ms,
  antialiasing 1.07 / 1.07, accumulation 0.99 / 0.99, instances 0.43 / 0.45, surfaces 0.71 per
  stage, so 1.42 for vertex and fragment / 1.42, tone mapping 0.13 per stage, so 0.26 / 0.26. The
  trace's command-buffer error table was empty (one-off, step 11b-2).
- **`metalperftrace listen`** (no `sudo` needed) on the default mode reported the window's layer
  at 4112 × 2580, 120.0 fps, 8.33 ms frame time with no spread, 0.4 ms from the CPU's start of a
  frame to its present, and every frame "Detached" (shown without the window server compositing
  it). Its "On-GPU Time" read 0.00 ms, so it doesn't see this app's GPU work. It also reported the
  process at 8853 MiB of memory, 5037 MiB of it Metal's, after the recordings (one-off, step 11b-2).
- **Settling limits compared:** the saved recordings re-scored at 2, 2.5 and 3 levels (above) and
  at 4 (one-off, step 11b-2).
- **Fill the GPU's rules:** `PathBudgetTests`, with made-up GPU times (rises, holds, never past
  16, stays at one when one fills the frame, backs off on long frames but lets a lone slow frame
  pass, doesn't swing, drops to one after a failed frame and holds there through a restart,
  stays at one while frames at one path run long, starts again for a new rate or size but not
  for an interval that only wobbles).
- **Fill the GPU in the window:** the tables above (step 12b). Its menu item was read and
  chosen by desktop control, and the overlay read "8 paths" with Fill the GPU and "1 path" with
  One a Frame at 30 fps. With another app using the GPU at the same time, it backed off from 3
  paths to 1–2 at 60 fps and missed no refresh (one-off, step 12b).
- **Heat:** two minutes of 4 paths a pixel at 120 fps (`--soak 120`): 57.2 W at 1578 MHz in the
  first minute, 51.8 W at 1542 MHz in the second, pressure Nominal throughout (one-off, step 11b-2).

## Not checked

- Fan speed and the Mac's temperatures: `powermetrics` on this macOS gives the thermal pressure
  level only.
- A window smaller than full screen, other Macs, and battery power. Fill the GPU over a long
  session (a soak at its counts) and with Image → Depth of Field on.
- The whole Mac's power at the wall: `powermetrics`' watts are the GPU's and the CPU's alone.

## Known limits

- Two runs showed frames not shown with nothing in front of the window, one in each of the two
  measuring sessions (about 10 and 15 minutes of runs): 809 in a 15 s run of the plain studio
  light at 120 fps (taken again: 0), and 190 in the soak's second minute. The system log couldn't be read from the measuring session, so whether
  these were GPU hangs ([gpu-failures.md](gpu-failures.md)) is not known.
- The numbers are this Mac's. A smaller or larger GPU, or a smaller window, changes every row.
- `powermetrics` samples once a second, so a run's watts are the mean of 13–15 samples, and
  differ by a few watts from session to session (the default mode at 60 fps: 12.2 W at 1292 MHz
  in one session, 8.1 W at 1011 MHz in the next).

## Decisions

- **Image quality first** (owner, 2026-12-06): by default the window uses all the GPU it has, so it
  looks better on faster GPUs years from now without a code change (as glclock did). Every effect
  stays a menu switch, to turn on and off for fun. Frame Rate offers 30 for fun and low power: it
  doesn't improve the picture.
- **No fixed quality presets** (owner, 2026-12-06; was step 16): Fill the GPU does that job, and the
  frame rate and the switches stay in the menus.
- **Lamp shadows on by default although 120 fps full screen won't hold** (owner, 2026-12-07):
  Lighting → Lamp Shadows off brings it back. Performance → Resolution Scaling → Dynamic doesn't step in
  at about 104 fps: it scales only under 75% of the rate (owner, 2026-12-07); 50% holds 120
  ([resolution-scaling.md](resolution-scaling.md)).

- **Fill the GPU at every frame rate** (owner, 2026-12-06, step 12b): image quality first. A
  lower frame rate saves power only with One a Frame, the menu toggle; a separate
  low-power 30 fps was offered and not chosen.
- **The budget climbs one path at a time and backs off on the mean or on long frames** (step
  12b): 80% and 92% of the frame, two long frames a half second and a 30 s hold are first
  guesses; on the running window they gave the counts above with at most 2 missed refreshes in 15 s (measured
  before the long-frame rule was added in review; the run after it was disturbed by another app
  on the GPU, so the table wasn't taken again). Rejected:
  predicting the count from one frame's pass times, which macOS's clock changes mislead.
- **Whole paths only** (step 12b): at 120 fps full screen there's no room for a second path;
  tracing a second on part of the pixels is parked in `docs/ideas.md`.

- **A smaller image enlarged by MetalFX only when the rate falls well short** (step 11b-2, then
  step 14a): on the M4 Max it buys little. Step 11b-2 timed MetalFX's denoiser enlarging (4.5 ms
  from a third at 3456 × 2234); step 14a's temporal scaler took about 3.7 ms at 50% full screen in
  the running app, against 1.0 with blank inputs. It was built for GPUs that can't hold the chosen
  rate at one path, such as the M4 Pro above (owner, 2026-12-07):
  [resolution-scaling.md](resolution-scaling.md). Power falls far more from a lower frame rate:
  42 W at 120 fps, 8–12 W at 60.
- **Settling is judged within 2.5 levels of a 256-sample still** (step 11b-2): above
  accumulation's floor (1.4–1.7 levels at frame 119), below MetalFX's plateau (4.0). Reasons
  under "How it works".
- **Measured full screen from View → Reset View, with statistics off** (step 11b-2): full screen
  is the heaviest case, the view decides how many pixels are traced, and the statistics overlay
  is not part of the picture.

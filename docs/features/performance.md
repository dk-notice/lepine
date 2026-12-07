# Performance

## What it does

This page records what the window costs in each mode, at each frame rate, on a MacBook Pro with
an M4 Max (40-core GPU, macOS 27.0, on AC power), full screen at 4112 × 2580 pixels, from View →
Reset View's camera, with the watch running. It gives GPU power in watts, the GPU's clock and
idle time, each pass's GPU time, and how fast the ray-traced grain settles after the camera
moves. `scripts/measure-performance.py` repeats every measurement, so a later step (12b, 14) can
compare before and after.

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

Wait for `Password:` before typing into the `powermetrics` terminal. The script changes the
app's View settings, which are kept for the next launch: `defaults export
io.github.dk-notice.lepine <file>` first, `defaults import` afterwards. While `--settling` runs
the watch stands still on purpose.

A row of the output:

```
  ray-traced, accumulation @120                fps  119.7 missed    4 not-shown    0 gpu-ms   7.43 slowest  10.54 | gpu  42.3 W cpu   0.1 W clock  1578 MHz idle   0.1% pressure Nominal (13 s)
    19:12:46–19:13:01 thermal nominal passes instances 0.36 surfaces 1.41 ray-tracing 3.60 accumulation 0.98 antialiasing 1.07 tone-mapping 0.28
```

A row starting with `!` had frames not shown (the window covered), frames that failed on the
GPU, or ray-traced paths dropped (`failed` and `bad-paths` in the `frames` reply): take it again.

## How it works

`scripts/measure-performance.py` talks to the window over the control channel
([control-channel.md](control-channel.md)). It first sets full screen and View → Reset View.
Each run then sets every View option to a known value (the defaults, statistics off), waits 5 s,
and asks `frames 15`. `powermetrics` writes a sample a second to its file. The script averages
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
  history fades at a fixed rate per frame, whatever each frame adds.
- **MetalFX's frames plateau at 4.0 levels:** its picture is softer than the still. Its seconds
  would also be wrong, since it runs at 28 fps whatever the chosen rate.
- **The modes without ray tracing have no grain:** their still is studio-lit too, so frame 0 is
  already within 0.7.

## Files

- `scripts/measure-performance.py`: the runs, the `powermetrics` averaging, `--soak` and
  `--settling`.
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
- **Heat:** two minutes of 4 paths a pixel at 120 fps (`--soak 120`): 57.2 W at 1578 MHz in the
  first minute, 51.8 W at 1542 MHz in the second, pressure Nominal throughout (one-off, step 11b-2).

## Not checked

- Fan speed and the Mac's temperatures: `powermetrics` on this macOS gives the thermal pressure
  level only.
- A window smaller than full screen, other Macs, and battery power.
- The whole Mac's power at the wall: `powermetrics`' watts are the GPU's and the CPU's alone.

## Known limits

- Two runs showed frames not shown with nothing in front of the window, one in each of the two
  measuring sessions (about 10 and 15 minutes of runs): 809 in a 15 s run of the plain studio
  light at 120 fps (taken again: 0), and 190 in the soak's second minute. The system log couldn't be read from the measuring session, so whether
  these were the GPU hangs in [bugs.md](../bugs.md) is not known.
- The numbers are this Mac's. A smaller or larger GPU, or a smaller window, changes every row.
- `powermetrics` samples once a second, so a run's watts are the mean of 13–15 samples, and
  differ by a few watts from session to session (the default mode at 60 fps: 12.2 W at 1292 MHz
  in one session, 8.1 W at 1011 MHz in the next).

## Decisions

- **A smaller image enlarged by MetalFX is not worth building** (step 11b-2). The default
  already meets 120 fps full screen. Enlarging a third-size image alone took 4.5 ms at
  3456 × 2234 in step 7b-2 ([ray-tracing.md](ray-tracing.md)), more than the 3.6 ms the whole
  ray-tracing pass takes at 4112 × 2580, of which a third-size image would save about two thirds. Power falls far more
  from a lower frame rate: 42 W at 120 fps, 8–12 W at 60.
- **Settling is judged within 2.5 levels of a 256-sample still** (step 11b-2): above
  accumulation's floor (1.4–1.7 levels at frame 119), below MetalFX's plateau (4.0). Reasons
  under "How it works".
- **Measured full screen from View → Reset View, with statistics off** (step 11b-2): full screen
  is the heaviest case, the view decides how many pixels are traced, and the statistics overlay
  is not part of the picture.

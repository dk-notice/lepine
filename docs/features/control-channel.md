# Control channel

## What it does

Started with `--control`, the running app takes plain-text commands over a local socket. Each
command gets one line back. Anything the menus, the mouse and the statistics overlay do can
be done by text: change a setting, read the frame rate and GPU time, read or move the camera,
save a screenshot of the window, read the time the hands show. For measuring (step 11b) it also
gives each GPU pass's time and the Mac's thermal state, records a run of frames, renders a clean
still of the same view, stops the watch, and sets the ray-traced paths a pixel each frame. It
lets a script or a Claude session check and measure the real window without clicking menus. It
is off unless asked for.

```
$ printf 'stats\ntime\n' | nc -U "$(getconf DARWIN_USER_TEMP_DIR)lepine-control.sock"
fps 119.9 gpu-ms 7.04 slowest-ms 7.47 size 4080x2422 paths 1 scale 100% failed 0 bad-paths 0 gpu-busy 99 gpu-mhz 1578 gpu-w 48.0 gpu-memory-mb 1883 app-cpu 24 thermal nominal passes instances 0.89 surfaces 1.44 ray-tracing 3.45 accumulation 0.90 antialiasing 0.98 tone-mapping 0.26
16:01:14.272
```

## How to use it

Start the app with `--control`, then send lines with `nc -U` (part of macOS):

```
swift run Lepine --control                          # or: open build/Lepine.app --args --control
S="$(getconf DARWIN_USER_TEMP_DIR)lepine-control.sock"
echo 'get' | nc -U "$S"                             # every option's value
printf '%s\n' 'set dial full' 'camera yaw 3.1416 pitch 0' | nc -U "$S"
echo "screenshot $PWD/build/shot.png" | nc -U "$S"
```

`--control` listens at `lepine-control.sock` in the user's own temporary folder
(`getconf DARWIN_USER_TEMP_DIR`). `--control <path>` picks another path. A relative path is taken
from the current folder, which is `/` for an app started with `open`, so give `open` an absolute
path. The app prints where it listens on standard error. It quits listening, and removes the
file, when it quits.

| Line | Reply |
|---|---|
| `help` | the commands and every option's choices, on one line |
| `get` | every option as `name=value`, separated by spaces |
| `get <option>` | its value |
| `set <option> <value>` | `ok`; the same as choosing it in its menu |
| `stats` | `fps <n> gpu-ms <mean> slowest-ms <max> size <w>x<h> paths <n> scale <percent>% failed <n> bad-paths <n> gpu-busy <percent> gpu-mhz <MHz> gpu-w <watts> gpu-memory-mb <MB> app-cpu <percent> thermal <state> passes <pass> <ms> …`, over the last half second; `scale` is the share of the width and height traced (Performance → Resolution Scaling) (`failed` and `bad-paths` since the window began measuring: below); `gpu-busy` to `app-cpu` are the overlay's readings from the Mac (percentages without a sign; MB of 2^20 bytes; the watts, clock and CPU over the half second before: step 14a-3, [app-and-render.md](app-and-render.md), "Statistics overlay"), each left out when the overlay would show "–"; `gpu-ms` and `slowest-ms` are left out when no GPU time has come back yet, `passes` when no pass was timed |
| `frames <seconds>` | after recording 1 to 60 s of frames: `frames <n> missed <refreshes> not-shown <n> failed <n> bad-paths <n> gpu-ms <mean> slowest-ms <max> prepare-slowest-ms <max> pose-error-ms <mean> worst-ms <max> over <s> s at <rate> fps thermal <state> passes <pass> <ms> …` (below); `gpu-ms` and `slowest-ms` left out when no GPU time came back, `pose-error-ms` and `worst-ms` when no frame was shown |
| `camera` | `yaw <rad> pitch <rad> distance <mm> target <x> <y> <z>` |
| `camera [yaw <rad>] [pitch <rad>] [distance <mm>] [target <x> <y> <z>]` | `ok`; sets only what it names, then keeps to the mouse's limits |
| `reset-view` | `ok`; View → Reset View |
| `screenshot <absolute path>` | `ok <w>x<h> <path>`: the window's next frame as a PNG |
| `record <frames> <absolute folder>` | `ok <n> frames <w>x<h> <folder>`: the window's next 1 to 120 frames, exactly as drawn, as `frame-000.png` … (the folder is made if needed) |
| `still <samples> <absolute path>` | `ok <w>x<h> <path> gpu-ms <ms>`: the window's view (camera, size, View settings, the moment of its last frame) rendered offscreen as a clean still, 1 to 4096 ray-traced paths a pixel, as `--render` renders stills; it waits for the window's frames on the GPU first, and is drawn again if it fails there ([gpu-failures.md](gpu-failures.md)) |
| `time` | the time the hands show, `HH:MM:SS.mmm` |
| `video [seconds <s>] [fps <n>] [size <w>x<h>] [speed <speed>] [orbit <turns>] [quality ray-traced\|window] [codec h264\|hevc\|prores] <absolute path>` | at once, `writing <frames> frames (<s> s at <n> a second), <w>x<h> <codec> to <path>`: File → Export Video…'s movie from the window as it is, written while the channel keeps answering; unnamed choices are the sheet's defaults, and the speed the window's ([video-export.md](video-export.md)) |
| `video status` | `writing <done>/<frames> frames to <path>`, `finished <path>`, `cancelled <path>: nothing kept`, `failed <path>: <reason>`, or `no movie written yet` |
| `video cancel` | `cancelling <path>`; the movie stops after the frame being drawn and nothing is kept |

Options, by the names `--render` uses where it has them: `dial` (ring, full, none), `frame`,
`finishes` (all, none, or `cotes,perlage,graining,bluing` joined by commas), `ray-tracing`,
`reflections` (off: Lighting → Ray Tracing → Shadows), `lamp-shadows` (Lighting → Lamp Shadows, with or without ray tracing), `moving-light` (Lighting → Moving Light: [moving-light.md](moving-light.md)), `denoiser` (accumulation, metalFX, none), `ambient-occlusion`, `antialiasing`,
`depth-of-field` (off, f/16, f/8, f/4), `speed` (stopped, 1/1000, 1/100, 1/10, real-time, x10, x60, x3600: [speed.md](speed.md)), `frame-rate`
(120, 60, 30), `statistics`, `fullscreen`, `paths` (fill, one: Performance → Ray Tracing Paths), `scaling`
(off, dynamic, 50, 33: Performance → Resolution Scaling, [resolution-scaling.md](resolution-scaling.md)) and
`samples` (auto, 1, 2, 4, 8, 16). The others take `on` or
`off`. `speed stopped` (Time → Paused) holds the watch at the
time of the latest frame posed when the change is handled (frames are posed a few tens of ms ahead
of now), and the picture keeps still; `set samples` fixes the
ray-traced paths a pixel each window frame traces, in place of `paths`, until `set samples
auto` (the default), and isn't kept for the next launch. `get samples` gives the paths a pixel the
window traces now, whichever chose them (a fixed count even while ray tracing is off); `stats` gives it too, as `paths`. A mistake gets `error: <what was wrong>` and changes
nothing.

A `frames` check (step 11a) answers how well the window kept up:

```
$ echo 'frames 5' | nc -U "$S"
frames 616 missed 1 not-shown 0 failed 0 bad-paths 0 gpu-ms 7.03 slowest-ms 7.61 prepare-slowest-ms 2.04 pose-error-ms -0.00 worst-ms 8.33 over 5.15 s at 120 fps thermal nominal passes instances 0.85 surfaces 1.45 ray-tracing 3.42 accumulation 0.90 antialiasing 0.98 tone-mapping 0.26
```

- `frames`: frames prepared. `missed`: refreshes at the frame rate that showed no new frame
  (a gap of two intervals on screen is one). `not-shown`: frames rendered that never reached
  the screen (a display asleep or a window covered shows them all here).
- `failed`: frames whose GPU work failed (a GPU hang stopped by the system's watchdog, say); the
  window also logs the first of each run of failures (`Lepine: a frame failed on the GPU …`). `bad-paths`: ray-traced paths
  the tracer dropped because they came out infinite or not-a-number, or would have traced a ray
  that isn't traceable ([ray-tracing.md](ray-tracing.md), "Bad paths"). Both should be 0; either
  one spoils a measurement, which is taken again (`scripts/measure-performance.py` marks such a
  run with `!`). A failed frame usually shows in `not-shown` as well, since it never reached the
  screen. `stats` gives both counts since the window began measuring, because they are rare.
- `gpu-ms`, `slowest-ms`: GPU time a frame, as `stats` measures it. `prepare-slowest-ms`: the
  longest the CPU took to prepare a frame, which shows a stall such as posing a part
  separately (`state.md`, "Draw a frame from one `Calibre.pose(at:)`").
- `pose-error-ms`, `worst-ms`: how far the moment each frame was posed for missed the moment
  it was seen, the mean (positive: late) and the largest either way.
- `over`: the time really recorded, a little longer than asked. `at`: the frame rate the display
  link ran at when it ended.
- `thermal`, `passes`: as `stats` gives them (below), the thermal state read when the check
  ends and each pass's mean over the check.

## Measuring

**Pass times.** `stats` and `frames` end with each GPU pass's mean time a frame, in
milliseconds, in the order a frame runs them, over the frames that ran it: `instances` (the
frame's acceleration structure), `shadow-maps`, `occlusion-depths`, `occlusion`, `studio-light`, `surfaces`,
`ray-tracing`, `accumulation`, `antialiasing`, `depth-of-field`, `tone-mapping` and `capture` (a
screenshot's or recording's copy). MetalFX's denoiser isn't timed: it encodes its own work, and
shows only in `gpu-ms`. A pass's time is the GPU's busy time on it, not the frame's span, so the
passes don't add up to `gpu-ms` (which also counts gaps and other work inside each command
buffer's span). At full screen, ray tracing at 1 path a pixel took 3.3 ms and at 4, 11.3 ms
(the frame rate fell to 67), while the surfaces stayed at 1.4 ms.

**Thermal state.** What macOS says about heat (`ProcessInfo.thermalState`): `nominal`, `fair`,
`serious` or `critical` (`unknown` for a state a later macOS adds). Only `nominal` has been seen.

**Settling time.** How many frames the grain takes to settle after a camera move, against a clean
still of the same view, with the watch stopped so nothing else moves:

```
D=/tmp/settle; rm -rf $D; mkdir -p $D        # record doesn't empty its folder
echo 'set speed stopped' | nc -U "$S"; sleep 1   # the clock stops on the app's next update
printf '%s\n' 'camera yaw 0' "still 256 $D/still.png" 'camera yaw 0.3' | nc -U "$S"
sleep 1                                          # frames drawn turned away, to settle from
printf '%s\n' 'camera yaw 0' "record 120 $D/frames" | nc -U "$S"   # one connection: no frame between them
swift -O scripts/settling-time.swift $D/frames $D/still.png 2.5
```

Without the first pause the still may be posed a moment before the clock stopped; without the
second, no frame is drawn turned away and there is nothing to settle (1.8 levels from frame 0,
seen once).

The script prints each frame's distance from the still (the mean difference per color channel,
in 8-bit levels, over the movement's pixels: the background is exact in every frame) and the
first frame from which every frame stays within the limit (2.5 levels if not given; why: [performance.md](performance.md)), or `not
settled` with exit status 1. It reads every `frame-*.png` in the folder. Run it with `-O`:
unoptimized, 60 full-screen frames took 3.5 minutes, optimized 3.5 s.

## How it works

`ControlChannel` is a Unix-domain socket: a file other programs on the Mac can connect to. Only
the owner's account can open it (mode 0600, inside a folder only they can read), and it isn't a
network port. A thread waits for connections, and each connection gets a thread that reads lines.
For each line it waits up to 10 s for the reply (10 s plus the recording time for `frames`, longer for `record` and `still`: Known limits), then
answers `error: timed out`, so a client never hangs. A socket file left by an app that crashed is replaced. One that another running
Lepine still answers is left alone, and the new app runs on without a channel.

`ControlCommand` reads a line into a command, checking each value against the option's choices.
`RemoteControl` carries the command out on the main actor, in the main window, or in the first
Lepine window when none is in front.

- Settings are written to the app's user defaults under the keys the menus' `@AppStorage` uses
  (`ViewSettings`). SwiftUI sees the change, so the menu's checkmark moves and the setting is kept
  for the next launch.
- Speed isn't a kept setting. `set speed` posts a notification that the app turns into the same
  `WatchClock.setSpeed` call the Time menu makes.
- `fullscreen` calls the window's own full-screen toggle.

Pass times come from the GPU's timestamp counters (`PassTimer`). Apple GPUs sample them only at
stage boundaries (an encoder's start and end; probed on an M4 Max: draw and dispatch boundaries
aren't supported), so each pass is one encoder, made with its pass's name (`GPUPass`), and the
samples go into a counter sample buffer through the pass descriptor. A compute,
acceleration-structure or blit pass is timed start to end; a render pass as its vertex stage plus
its fragment stage, each start to end (Decisions). The buffer is read back when the frame's last
command buffer completes, ticks turned into seconds against a CPU timestamp taken with them, and
handed to the window with the frame's GPU time (`FrameTiming`). Frames are timed only when the
window measures (the statistics overlay, `--control` or a `frames` check) or while Fill the GPU
chooses the paths (Performance → Ray Tracing Paths, the default when ray-traced: [performance.md](performance.md))
or Dynamic the size (Performance → Resolution Scaling), and an untimed pass makes its encoder the plain
way. MetalFX's scaler and denoiser make their own encoders, so their time is in the frame's GPU
time but in no pass.

`record` hands each of the window's next frames to the control channel as a screenshot would
(below), and writes each PNG off the main thread as it arrives. `still` renders the window's
scene again offscreen, at the moment its last frame was posed for, with the window's own camera,
size and settings: ray-traced at the given paths a pixel if the window is ray-traced, else in the
window's lighting; supersampled if the window's antialiasing is on, as `--render` does. It runs
on the main thread, so the window stops drawing until it is done.

A screenshot is the frame as presented, not a fresh render. The window adds a copy of the
finished picture to its next frame (`FrameRenderer.renderFrame`'s `captureHandler`). The copy
goes into a buffer the CPU can read, and the PNG is written off the main thread. That needs a
drawable that can be copied from, so with `--control` the view is not "framebuffer only".
`--control` also gathers frame statistics all the time, overlay or not, so `stats` always has the
last half second. A frame whose command buffer failed on the GPU (a hang: `docs/bugs.md`) gives
no picture: `screenshot` answers an error, and so does `record` if any of its frames failed.

## Files

- `Sources/LepineApp/ControlChannel.swift`: the socket, its threads and the one-line replies.
- `Sources/LepineApp/ControlCommand.swift`: reading a line; the options and their choices.
- `Sources/LepineApp/RemoteControl.swift`: carrying commands out on the app.
- `Sources/LepineApp/FrontWindow.swift`: the window commands act on.
- `Sources/LepineApp/VideoExport.swift`: the movie `video` starts, and `video status`'s reply
  ([video-export.md](video-export.md)); `MovementView.swift`'s `videoStart` and holding still.
- `Sources/LepineApp/ViewSettings.swift`: the View settings' user-defaults keys and defaults,
  shared with `LepineApp`'s `@AppStorage`.
- `Sources/LepineApp/LepineMain.swift`: reads `--control`.
- `Sources/LepineApp/LepineApp.swift`: starts and stops the channel; turns `set speed` into a
  clock change.
- `Sources/LepineApp/MovementView.swift`: `WindowRenderer`'s screenshots (`captureNextFrame`),
  recordings (`recordFrames`), stills (`renderStill`, from `lastPosedTime`), paths a pixel
  (`liveSamplesPerPixel`), `latestStatistics` and `checkFrames(for:)`; the drawable not
  framebuffer-only with `--control`.
- `Sources/LepineApp/FrameCheck.swift`: what `frames` records and reports, and how pass times
  and the thermal state are written.
- `Sources/LepineApp/WatchClock.swift`: `stopped`.
- `Sources/Renderer/PassTimer.swift`, `GPUPass.swift`, `FrameTiming.swift`: pass times.
- `scripts/settling-time.swift`: a recording against a still.
- `scripts/measure-performance.py`: every mode measured in turn
  ([performance.md](performance.md)).
- `Sources/Renderer/FrameRenderer.swift` (`renderFrame`'s `captureHandler`) and
  `Sources/Renderer/OffscreenImage.swift` (`encodeCapture`): the copy of a presented frame.

## How it was checked

- `ControlCommandTests`:
  - every choice `help` lists for every option is accepted
  - values use `--render`'s names
  - wrong values, options and commands are refused with a message
  - `video` takes its choices by name in any order, each once, then a path with spaces; `video
    status` and `video cancel` (`videoTakesTheSheetsChoicesThenAPath`, step 17b)
  - `camera` sets only what it names and refuses anything but finite numbers
  - a screenshot path may hold spaces
  - `time` never shows 60 seconds
  - `frames` takes whole seconds from 1 to 60, and its reply may take that long plus 10 s
- `ControlCommandTests` (step 11b): `record` and `still` read with paths holding spaces, wrong
  counts and relative paths refused, long enough waits for both; `samples` takes only its
  choices; `speed stopped`. Step 12b: `paths` takes fill and one, `samples` takes auto, and
  each refuses the other's values
- `WatchClockTests.stoppedHoldsTheTimeShown`
- `FrameCheckTests`: what `frames` reports, from made-up frame times, including pass times
  averaged and listed in frame order, failed frames and dropped paths counted
  ([app-and-render.md](app-and-render.md))
- `PassTimerTests`: the passes of a ray-traced frame timed, each inside the frame's GPU time,
  and the passes of a studio-lit frame, with and without ambient occlusion; a render pass timed
  by its stages
- `LiveRayTracingTests.moreSamplesAFrameMakeLessGrain`: a raw frame at 4 paths a pixel is closer
  to the 1024-sample still than at 1
- `ControlChannelTests`, over a real socket:
  - lines get replies in order, and blank lines get none
  - a last line without a newline is answered
  - a reply is always one line
  - the socket has no permissions for the group or others
  - a stale socket is replaced, a live one kept, and closing removes the file
  - an ordinary file at the path is never deleted
- `onlyTheOwnerCanOpenTheSocket` failed with the umask and `chmod` taken out (one-off, step 10).
- `build/Lepine.app --control`, driven only over the socket (one-off, step 10):
  - every option set and read back
  - the dial side with the full dial: the hands matched the `time` reply
  - zoomed, panned and f/8, ray-traced
  - no finishes and no ray tracing
  - full screen, 4112×2580 at 120 fps
  - `stats` gave about 120 fps
  - 1/100 speed moved the watch 0.02 s in 2 s
  - wrong lines gave errors
  - quitting removed the socket

- `aRenderPassIsTimedByItsStages` failed with render passes timed from the vertex stage's
  start to the fragment stage's end (one-off, step 11b).
- `build/Lepine.app --control` at 4080×2422, ray-traced (one-off, step 11b): pass times read in
  every lighting mode, with depth of field, and at `samples` 1 and 4; tone mapping read 6.7 ms
  of a 6.8 ms frame timed start to end, 0.25 ms by stage; `speed stopped` held `time`; `still
  256` took 3.0 s of GPU time; `record 60` right after a 0.3 rad turn and back took about a
  second, and the frames came 5.1 levels from the still at first, 2.5 after 60, within 4 from
  frame 20; with the final build and the recipe above, 4.9, 2.4 and frame 15.
- GPU hangs seen during these runs were found on `main` too, with an offscreen run of ray-traced
  frames (`docs/bugs.md`) (one-off, step 11b).

## Not checked

- Two windows open: commands go to the one in front; only one window was tried.
- A client hanging up before its reply. The socket is set not to raise SIGPIPE, which would
  otherwise kill the app, but that path wasn't exercised.
- A relative `--control` path.
- A `still` at thousands of paths a pixel. (`record 120` at full screen ran in step 11b-2's
  settling times: [performance.md](performance.md).)
- Thermal states other than `nominal`.

## Known limits

- Screenshots show the Metal picture only, not the statistics overlay, which is a label on top.
- A minimized window refuses screenshots. A window that isn't drawing (covered, on another
  Space) times out after 10 s, and `stats` refuses numbers more than 2 s old.
- `set fullscreen` answers before the animation ends (about a second). Wait before measuring.
- `frames` during a frame-rate change mixes both rates' frames and judges gaps by the rate at its
  end; wait a second after `set frame-rate`. One check at a time: a second gets an error. A
  minimized window is refused at once; a check that drew no frames (window hidden, display
  asleep) answers `error: no frames drawn`.
- A setting the menu greys out (the denoiser with ray tracing off) can still be set. It is
  stored and has no effect, as in the menu.
- With `--control`, frame statistics and pass times are gathered every frame and the drawable
  isn't framebuffer-only. Neither cost was measured. Without `--control` the drawable is
  framebuffer-only, and statistics are gathered only while View → Show Statistics is on; pass
  times are also sampled every frame while Fill the GPU chooses the paths. With `--control` the
  Mac's readings (step 14a-3) are also taken every half second, hidden or not: an IOReport sample
  of about 4 ms on a background queue, not measured against the frames, and running during
  `scripts/measure-performance.py`'s `powermetrics` runs.
- A pass's time counts any overlap with other work on the GPU, and depends on the GPU's clock,
  which macOS changes with the load.
- `frames` reads the thermal state once, at its end.
- `still` stops the window drawing until it is done (3 s at 256 paths a pixel full screen), and
  answers `error: no frame drawn yet` before the window's first frame. It isn't refused for a
  minimized window, as `screenshot` and `record` are.
- While a movie is written (`video` or File → Export Video…) the window holds still, so `stats`,
  `frames`, `screenshot`, `record` and `still` answer `error: the window holds still while a movie
  is written`. A `video` started over the channel shows no sheet: `video status` follows it.
- Replies wait longer than 10 s for `record` (10 s plus a quarter second a frame: 40 s for 120)
  and `still` (120 s).
- A `record` whose reply timed out (the window stopped drawing) stays waiting for its frames:
  another `record` is refused until the window draws them, and they are then written late.
- `record` keeps each frame until its PNG is written: at full screen (about 40 MB a frame) and
  120 fps, frames come faster than they are written, and 120 of them can hold several GB.

## Decisions

- A Unix socket, off by default, not a network port: local only, and only the owner's account can
  open it (step 10, plan agreed by the owner 2026-12-06).
- Plain POSIX sockets, not Network.framework: well known, and few lines. Connections wait in
  `poll()` rather than a blocking `accept()`, which closing the socket doesn't reliably wake on
  macOS. Only the listening thread closes it, so its descriptor can't be reused under it (step
  10, from the code review).
- `set` goes through the menus' user-defaults keys, so the menu and the next launch agree with
  what was set. It doesn't keep a second copy of the settings (step 10).
- Screenshots copy the presented drawable rather than rendering again, so they show exactly what
  the window shows, accumulation and antialiasing included (step 10).
- One reply line per line, `ok` or `error: …` for commands that change something, so a script
  can read replies without a parser (step 10).
- Full screen and the hands' time added to the plan's list (owner agreed 2026-12-06): step 11
  measures full screen.
- The frame check is a command, `frames <seconds>`, not a separate `--measure-frames` launch, so
  step 11b can measure mode after mode without relaunching (owner agreed, 2026-12-06).
- A render pass is timed as its vertex stage plus its fragment stage: timed from the vertex
  stage's start to the fragment stage's end, tone mapping took 6.7 ms of a 6.8 ms frame, as the
  vertex stage starts early alongside earlier work (step 11b).
- `samples` is the control channel's only, not a menu choice (owner agreed, 2026-12-06): a
  measuring aid. (A stopped watch was too, until step 13c made it Time → Paused.) Since step 12b Performance → Ray Tracing Paths chooses the
  paths, and `samples` overrides it until `auto`. `samples` takes doublings up to one batch of
  paths (16), the plan's 1, 2 and 4 among them.
- Settling is judged against a `still` of the window's own view, not `--render`, whose cameras
  are presets; with the watch stopped, so turning wheels don't count as grain (owner agreed,
  2026-12-06).
- Untimed passes make their encoders the plain way, as before step 11b, not through an empty
  pass descriptor (step 11b).

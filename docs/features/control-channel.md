# Control channel

## What it does

Started with `--control`, the running app takes plain-text commands over a local socket. Each
command gets one line back. Anything the View menu, the mouse and the statistics overlay do can
be done by text: change a setting, read the frame rate and GPU time, read or move the camera,
save a screenshot of the window, read the time the hands show. It lets a script or a Claude
session check and measure the real window without clicking menus. It is off unless asked for.

```
$ printf 'set ray-tracing off\nstats\ntime\n' | nc -U "$(getconf DARWIN_USER_TEMP_DIR)lepine-control.sock"
ok
fps 119.9 gpu-ms 3.50 slowest-ms 4.39 size 2560x1600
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
| `set <option> <value>` | `ok`; the same as choosing it in the View menu |
| `stats` | `fps <n> gpu-ms <mean> slowest-ms <max> size <w>x<h>`, over the last half second; `gpu-ms` and `slowest-ms` are left out when no GPU time has come back yet |
| `frames <seconds>` | after recording 1 to 60 s of frames: `frames <n> missed <refreshes> not-shown <n> gpu-ms <mean> slowest-ms <max> prepare-slowest-ms <max> pose-error-ms <mean> worst-ms <max> over <s> s at <rate> fps` (below); `gpu-ms` and `slowest-ms` left out when no GPU time came back, `pose-error-ms` and `worst-ms` when no frame was shown |
| `camera` | `yaw <rad> pitch <rad> distance <mm> target <x> <y> <z>` |
| `camera [yaw <rad>] [pitch <rad>] [distance <mm>] [target <x> <y> <z>]` | `ok`; sets only what it names, then keeps to the mouse's limits |
| `reset-view` | `ok`; View → Reset View |
| `screenshot <absolute path>` | `ok <w>x<h> <path>`: the window's next frame as a PNG |
| `time` | the time the hands show, `HH:MM:SS.mmm` |

Options, by the names `--render` uses where it has them: `dial` (ring, full, none), `frame`,
`finishes` (all, none, or `cotes,perlage,graining,bluing` joined by commas), `ray-tracing`,
`denoiser` (accumulation, metalFX, none), `ambient-occlusion`, `antialiasing`,
`depth-of-field` (off, f/16, f/8, f/4), `speed` (real-time, 1/10, 1/100), `frame-rate`
(120, 60, 30), `statistics` and `fullscreen`. The others take `on` or `off`. A mistake gets `error: <what was wrong>` and changes
nothing.

A `frames` check (step 11a) answers how well the window kept up:

```
$ echo 'frames 10' | nc -U "$S"
frames 1226 missed 0 not-shown 0 gpu-ms 7.46 slowest-ms 8.88 prepare-slowest-ms 2.95 pose-error-ms -0.22 worst-ms 16.67 over 10.22 s at 120 fps
```

- `frames`: frames prepared. `missed`: refreshes at the frame rate that showed no new frame
  (a gap of two intervals on screen is one). `not-shown`: frames rendered that never reached
  the screen (a display asleep or a window covered shows them all here).
- `gpu-ms`, `slowest-ms`: GPU time a frame, as `stats` measures it. `prepare-slowest-ms`: the
  longest the CPU took to prepare a frame, which shows a stall such as posing a part
  separately (`state.md`, "Draw a frame from one `Calibre.pose(at:)`").
- `pose-error-ms`, `worst-ms`: how far the moment each frame was posed for missed the moment
  it was seen, the mean (positive: late) and the largest either way.
- `over`: the time really recorded, a little longer than asked. `at`: the frame rate the display
  link ran at when it ended.

## How it works

`ControlChannel` is a Unix-domain socket: a file other programs on the Mac can connect to. Only
the owner's account can open it (mode 0600, inside a folder only they can read), and it isn't a
network port. A thread waits for connections, and each connection gets a thread that reads lines.
For each line it waits up to 10 s for the reply (10 s plus the recording time for `frames`), then
answers `error: timed out`, so a client never hangs. A socket file left by an app that crashed is replaced. One that another running
Lepine still answers is left alone, and the new app runs on without a channel.

`ControlCommand` reads a line into a command, checking each value against the option's choices.
`RemoteControl` carries the command out on the main actor, in the main window, or in the first
Lepine window when none is in front.

- Settings are written to the app's user defaults under the keys the menus' `@AppStorage` uses
  (`ViewSettings`). SwiftUI sees the change, so the menu's checkmark moves and the setting is kept
  for the next launch.
- Speed isn't a kept setting. `set speed` posts a notification that the app turns into the same
  `WatchClock.setSpeed` call View → Speed makes.
- `fullscreen` calls the window's own full-screen toggle.

A screenshot is the frame as presented, not a fresh render. The window adds a copy of the
finished picture to its next frame (`FrameRenderer.renderFrame`'s `captureHandler`). The copy
goes into a buffer the CPU can read, and the PNG is written off the main thread. That needs a
drawable that can be copied from, so with `--control` the view is not "framebuffer only".
`--control` also gathers frame statistics all the time, overlay or not, so `stats` always has the
last half second.

## Files

- `Sources/LepineApp/ControlChannel.swift`: the socket, its threads and the one-line replies.
- `Sources/LepineApp/ControlCommand.swift`: reading a line; the options and their choices.
- `Sources/LepineApp/RemoteControl.swift`: carrying commands out on the app.
- `Sources/LepineApp/ViewSettings.swift`: the View settings' user-defaults keys and defaults,
  shared with `LepineApp`'s `@AppStorage`.
- `Sources/LepineApp/LepineMain.swift`: reads `--control`.
- `Sources/LepineApp/LepineApp.swift`: starts and stops the channel; turns `set speed` into a
  clock change.
- `Sources/LepineApp/MovementView.swift`: `WindowRenderer`'s screenshots (`captureNextFrame`),
  `latestStatistics` and `checkFrames(for:)`; the drawable not framebuffer-only with `--control`.
- `Sources/LepineApp/FrameCheck.swift`: what `frames` records and reports.
- `Sources/Renderer/FrameRenderer.swift` (`renderFrame`'s `captureHandler`) and
  `Sources/Renderer/OffscreenImage.swift` (`encodeCapture`): the copy of a presented frame.

## How it was checked

- `ControlCommandTests`:
  - every choice `help` lists for every option is accepted
  - values use `--render`'s names
  - wrong values, options and commands are refused with a message
  - `camera` sets only what it names and refuses anything but finite numbers
  - a screenshot path may hold spaces
  - `time` never shows 60 seconds
  - `frames` takes whole seconds from 1 to 60, and its reply may take that long plus 10 s
- `FrameCheckTests`: what `frames` reports, from made-up frame times ([app-and-render.md](app-and-render.md))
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

## Not checked

- Two windows open: commands go to the one in front; only one window was tried.
- A client hanging up before its reply. The socket is set not to raise SIGPIPE, which would
  otherwise kill the app, but that path wasn't exercised.
- A relative `--control` path.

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
- With `--control`, frame statistics are gathered every frame and the drawable isn't
  framebuffer-only. Neither cost was measured; both are off without `--control`.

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

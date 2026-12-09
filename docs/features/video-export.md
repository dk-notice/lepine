# Video export

## What it does

`Lepine --video clip.mp4` writes a movie of the movement without opening a window: every frame
drawn as `--render` draws a still, posed for its own moment, so the wheels turn and the hands
keep time exactly over any length. Slow motion, fast motion and a camera turning round the
movement are options. The movie is H.264, HEVC or ProRes and
plays in QuickTime with the same colors as the PNG stills. AVFoundation picks the encoder: the
Mac's media engine where it has one for the codec.

For example, `--video clip.mp4 --duration 10 --speed 1/10 --orbit 1 --time 10:08:30` gives ten
seconds of one watch second, the camera going once round from the back to the dial and back:
300 frames at 1920 × 1080, ray-traced, a 21 MB file, made in 92 s on an M4 Max.

In the app, **File → Export Video… (⌘E)** makes the same movies from the window's view, with an
estimate of the time and file size, and shows progress on the sheet and on the Dock icon.

## How to use it

### In the app

File → Export Video… opens a sheet on the front window:

| Choice | Takes | Default |
|---|---|---|
| Length (seconds) | any number above 0, up to 108,000 frames (an hour at 30 a second) | 10 |
| Frame rate | 24, 30 or 60 a second | 30 |
| Size | 1280 × 720, 1920 × 1080, 3840 × 2160 | 1920 × 1080 |
| Speed | the Time menu's speeds, Paused included | the window's |
| Turns round | the camera's turns about the vertical, up to 100 either way | 0 |
| Quality | Ray-traced (best), or As in the window (faster) | Ray-traced |
| Format | H.264, HEVC, ProRes 422 | H.264 |

Under them a line reads, for example, `300 frames · about 2 min 8 s · about 5.6 MB`. Export… checks
the choices, then asks where to save (a `.mp4`, or a `.mov` for ProRes). The movie starts from the
window as it is at that moment: the time on its hands, its camera, the Movement, Lighting and Image
menus' settings and the studio's turn. Changing them afterwards doesn't reach the movie.

While it writes, the sheet shows the file's name, a progress bar, `37 of 300 frames · about 1 min 12 s
left` and Cancel (or Esc), and the Dock icon carries a progress bar. The window holds still on its
last frame until the movie is done; the menus still answer. At the end the sheet says `Saved
<name>` with Show in Finder, `Cancelled: nothing was kept.`, or `Failed: <reason>`, and Close
puts it away. Lepine doesn't quit while the sheet is up, so Cancel comes first; a movie started
over the control channel (no sheet) is cancelled by quitting, its partial file removed.

Over the control channel, `video`, `video status` and `video cancel` do the same
([control-channel.md](control-channel.md)).

### From the command line

```
swift run Lepine --video clip.mp4                                # 10 s, 30 frames a second, 1920x1080, H.264, from now
swift run Lepine --video clip.mp4 --duration 4 --fps 60          # length in seconds of movie; 1 to 120 frames a second
swift run Lepine --video clip.mp4 --speed 1/10                   # slow motion: 0 (paused), 1/1000, 1/100, 1/10, 1, 10, 60, 3600
swift run Lepine --video clip.mp4 --orbit 1                      # the camera goes once round the movement
swift run Lepine --video clip.mp4 --codec hevc                   # h264 (default), hevc, or prores into a .mov
swift run Lepine --video clip.mov --codec prores --size 3840x2160
swift run Lepine --video clip.mp4 --ray-tracing window           # the window's quicker look
```

Every `--render` option but `--render` itself works the same way for each frame: `--time` (the
first frame's time; now without it), `--size` (1920x1080 without it, not `--render`'s 1280x800),
`--view`, `--dial`, `--frame`, `--ray-tracing`, `--samples`, `--finishes`, `--light-turn` and the
rest ([App window and offscreen render](app-and-render.md)).

- `--duration`: seconds of movie, a plain positive number (`10`, `2.5`); 10 by default. The frames
  are duration × rate, rounded; at most 108,000.
- `--fps`: a whole number from 1 to 120; 30 by default.
- `--speed`: watch seconds per second of movie, one of the Time menu's speeds written as a number
  ([Speed](speed.md)); 1 by default. At ×3600 the hands run past midnight as the window's do.
- `--orbit`: turns of the camera about the vertical over the movie, a plain number up to 100
  either way (`-1` turns the other way); 0 by default. A whole number loops without a repeated
  frame.
- `--codec`: `h264` (plays anywhere), `hevc` (about half the size), `prores` (ProRes 422, for
  editing). H.264 and HEVC go in a `.mp4` or `.mov` and need an even width and height; ProRes
  only in a `.mov`.

While it runs in a terminal it shows `Frame 37 of 300`. On success it prints
`Wrote 300 frames (10 s at 30 a second), 1920x1080 H.264 to <absolute path> in 92.2 s` and exits
with 0. A bad command line prints the usage (after the reason, for a wrong extension, an odd size,
fewer than one frame or too many) and exits with 2. A size the encoder can't take, a target that
is a folder, or a failure while drawing or encoding prints the reason alone and exits with 1. It
doesn't create folders.

## How it works

- `VideoCommand` takes the video's own options out of the command line and hands the rest, with
  `--render <movie path>`, to `RenderCommand.parse`, so a frame takes exactly the options a still
  does. The result is a `Movie`: the still's options, the start time, duration, frame rate, codec,
  orbit and speed.
- Frame `n` shows the start plus `n ÷ fps × speed` watch seconds, and the camera turned
  `orbit × n ÷ frames` times round, both worked out from the frame number (`Movie.time(atFrame:)`,
  `Movie.camera(atFrame:)`), never added up, so nothing drifts. Each frame is drawn by
  `RenderCommand.frame`, the one function `--render` also draws with.
- With a still lighting (the default, ray-traced at 256 samples a pixel), each frame is a whole
  still on its own. With a window lighting (`--ray-tracing window` or `off`) one `FrameHistory`
  runs through the movie: first 60 window frames ending at frame 0, paced as the movie runs (and
  turning with the orbit), as `--render` warms up a still's; then between movie frames the window
  frames the window would draw at 120 a second (4 for 30 fps, rounded), keeping the last, so the
  accumulation and antialiasing settle as on screen.
- `MovieWriter` sends each frame straight to AVFoundation's encoder as it is drawn. The movie is
  written to a hidden `.<name>.partial.<ext>` beside the target, read back to check it holds every
  frame and lasts frames ÷ rate seconds, and only then moved over the target, so a failed or
  cancelled movie never replaces a good one.
- **Color:** the frames are 8-bit sRGB. The movie and each pixel buffer are tagged Rec.709 primaries
  and matrix with the sRGB transfer curve; tagged with Rec.709's own curve, players show
  mid-tones lighter than the stills (Foldscape measured this; `MovieTests` sees it too, below).
- H.264 and HEVC use constant quality (0.85 and 0.75), so the file's size follows the picture:
  Foldscape's values, measured there to leave an error of about 1.7 levels in 255.
- The command runs the drawing and encoding on the main actor, which `dispatchMain` serves until
  the work calls `exit`.
- **In the app** (step 17b): `VideoExportChoices` holds the sheet's choices and makes the `Movie`
  from what the window shows (`WindowRenderer.videoStart`): its last frame's moment, camera, menu
  settings, lighting and studio turn, and the clock's speed. "Ray-traced" sets the lighting to
  `--video`'s still (256 paths a pixel); "As in the window" keeps the window's own (ray-traced
  live with its denoiser, or the studio light), tracing every pixel (no Resolution Scaling) and one
  path a pixel, as `--ray-tracing window` does. `VideoExport` runs `Movie.write`, the same one
  `--video` runs, as a task on the main actor, one movie at a time for the whole app, since
  every window shares one renderer.
- While a movie is written every window's display link skips its frames (`VideoExport.isWriting`),
  so the movie has the GPU to itself. The frames are drawn on the main thread, which handles the
  menus and the sheet's Cancel between frames.
- **The time estimate:** `ExportEstimate` renders trial frames with the movie's own settings at a
  quarter and half its width and height (after one tiny untimed frame), timing each by the clock
  (a window lighting: 4 frames after 4 untimed), and fits a fixed time plus a time per pixel
  through the two. That time a frame, times the frames the movie will draw (for the window lighting, the warm-up
  and the window frames between movie frames as well), is the estimate. It is measured again
  0.3 s after the quality or size changes, and holds up the window for the trial frames. During
  the export, the time left is the time so far per frame times the frames left.
- **The size estimate:** bytes a pixel of each frame for each codec, measured on Lepine's own
  movies, with one rate for a still camera and one for a turning camera (`ExportEstimate.bytesPerPixel`):

  | Codec | Still camera | One turn round |
  |---|---|---|
  | H.264 | 0.0090 (1.1 MB) | 0.048 (6.0 MB) |
  | HEVC | 0.0044 (0.55 MB) | 0.029 (3.6 MB) |
  | ProRes 422 | 0.23 (28 MB) | 0.19 (23 MB) |

  Each from a 2-second `--video` at 1920 × 1080, 30 a second, ray-traced, from 10:08:30 (the file's
  size in brackets).
- `DockProgress` draws the app icon with a bar across its bottom, redrawn every half percent.

## Files

- `Sources/LepineApp/VideoCommand.swift`, `Movie.swift`, `MovieWriter.swift`, `RenderCommand.swift`
  (`frame`), `LepineMain.swift`.
- In the app: `VideoExportSheet.swift`, `VideoExportChoices.swift`, `ExportEstimate.swift`,
  `VideoExport.swift`, `DockProgress.swift`, `FrontWindow.swift`; `MovementView.swift`
  (`videoStart`, holding still), `LepineApp.swift` (the menu item, quitting), `ControlCommand.swift`
  and `RemoteControl.swift` (`video`).
- `Tests/AppTests/VideoCommandTests.swift`, `Tests/AppTests/MovieTests.swift`,
  `Tests/AppTests/VideoExportChoicesTests.swift`, `Tests/AppTests/VideoExportTests.swift`,
  `Tests/AppTests/ControlCommandTests.swift` (`videoTakesTheSheetsChoicesThenAPath`).

## How it was checked

- `VideoCommandTests`: the defaults (10 s at 30 a second, 1920 × 1080, H.264, from now, real time),
  `--render`'s options reaching the movie's picture options, bad command lines refused (rates, durations, codecs,
  speeds, an odd size for H.264, a still's `--render`, a wrong extension), each frame's moment at
  1/10 speed, past midnight at ×3600 and paused, and the orbit's camera at the middle and one
  frame after the end.
- `MovieTests`: a movie in each codec holds every frame and lasts frames ÷ rate seconds; a decoded,
  color-managed H.264 and HEVC frame matches the still of the same moment (mean difference under 3
  levels, no shift lighter or darker over 1); a movie cancelled partway leaves an earlier file at
  the same path untouched and no partial file.
- With the Rec.709 transfer curve planted in place of sRGB's, `aFrameLooksLikeTheStill` failed for
  both codecs: frames 4.2 levels off on average, 4.0 lighter. Clean, it measured 0.83 (H.264) and
  1.14 (HEVC) (one-off, step 17a).
- The 10-second 1/10-speed orbit above was made and four of its frames looked at: the back at the
  start, edge-on a quarter and three quarters round, the dial at the half with the hands at 10:08
  (one-off, step 17a). A 0.5 s ProRes movie with `--ray-tracing window` and an orbit was also
  written (one-off, step 17a).

- `VideoExportChoicesTests`: the sheet's choices made into a movie from the window's picture,
  the same movie `--video` makes from the same options, typed numbers out of range refused, every
  offered size, rate and format accepted, the estimate's arithmetic and wording.
  `VideoExportTests`: an export runs to the end and refuses a second meanwhile, a cancelled one
  keeps nothing, trial frames time a ray-traced still above a studio-lit frame.
  `ControlCommandTests.videoTakesTheSheetsChoicesThenAPath`: the control channel's `video`.
- In `build/Lepine.app --control` (one-off, step 17b): `video` wrote a 1280 × 720 ray-traced
  movie with a quarter turn (its first frame the window's back view, its last edge-on) and a
  ProRes movie in the window's look; `stats` was refused while writing and the window drew again
  after; `video cancel` kept no file; quitting during a 900-frame movie removed its partial file
  and closed the app; eight 0.5 s movies started one after another all finished. Quit with the
  sheet up (after a movie) was refused ("User canceled").
- With desktop control (one-off, step 17b): File → Export Video… opened the sheet with the
  defaults and `300 frames · about 2 min 8 s · about 5.6 MB`; the estimate followed a typed length;
  a 2 s full-HD ray-traced export through the save panel showed `28 of 60 frames · about 13 s left`
  with Cancel, then `Saved Lepine.mp4` with Show in Finder, in about the 27 s estimated. The first
  try of that export failed at its first frame ("The GPU couldn't finish the frame: Impacting
  Interactivity") together with a window frame; since, the movie waits for the window's frames
  on the GPU first (`FrameRenderer.waitUntilIdle`), and the eight movies above ran after that change.

## Not checked

- How a video plays and whether the motion looks smooth: judged by eye.
- 4K and larger sizes, and the encoders' size limits.
- The progress line and the exit codes, by hand only.
- The Dock icon's progress bar (desktop control can't see the Dock in the background), the sheet's
  pop-up menus (size, rate, speed, quality, format: the background tools can't open them), and
  Cancel clicked in the sheet (the control channel's `video cancel` runs the same `cancel`).
- That waiting for the window's frames removes the failure at an export's start: it was seen once,
  and 8 starts since aren't enough to tell. Since the GPU-hang bug session (2026-12-09) a frame
  that fails on the GPU is also drawn again, up to twice ([gpu-failures.md](gpu-failures.md));
  not seen working, as no frame failed.

## Known limits

- No motion blur: at real speed the balance's quick swings jump between frames. Slow motion
  (`--speed 1/10`) shows them.
- With `--ray-tracing window` and the accumulation, an orbit keeps the camera moving, so the
  accumulation never gets past 32 frames and the picture keeps the window's grain while the camera moves.
- Moving light isn't animated: `--light-turn` holds the studio at one angle for the whole movie.
- Stopping the command (Ctrl-C) leaves the hidden partial file beside the target; the next movie
  to the same name removes it.
- 8-bit frames only; no PNG sequence, no sound.
- In the app the window holds still while a movie is written, and the menus, Cancel and the
  sheet answer only between frames: about 0.45 s apart for a 1920 × 1080 ray-traced movie on an
  M4 Max, four times that at 3840 × 2160 (expected from the pixel count, not measured). Resizing
  the window meanwhile should leave its picture stretched until the movie is done (expected, not
  tried).
- The sheet offers three sizes; another size also works through the control channel's `video`.
  `--samples`, or a `--time` other than the window's, need `--video`; move the window's camera
  first (or `--view`) for another view.
- The time estimate's trial frames hold up the window for a moment each time the quality or size
  changes (about a tenth of a second for 1920 × 1080 ray-traced, worked out from a 0.3 s frame,
  not measured). It is not timed again when the window's menus change while the sheet is open.
  The estimate assumes the time a frame grows in a straight line with its pixels, and doesn't
  count encoding.
- The size estimate is a rough guide: it changes with what moves. Slow motion with a still camera
  makes much smaller files than the rate suggests, a fast orbit larger ones.
- Only one movie at a time, for the whole app.

## Decisions

- The encoder is Antikythera's `MovieWriter` (MIT, same owner), itself adapted from Foldscape's:
  frames go straight to the encoder instead of PNG files first, since each takes well under a
  second here, and so there is no resume (step 17a).
- HEVC is 8-bit, not the 10-bit the plan named, because the frames are 8-bit (owner agreed,
  2026-12-08).
- `--video` is its own option sharing `--render`'s, not `--render --video` (owner agreed the plan,
  2026-12-08); its default size is 1920 × 1080, a video size.
- Frame 0 shows `--time`; `--speed` takes the Time menu's speeds only, so a video and the window
  run at the same choices (step 17a).
- Ray-traced stills by default: each frame is clean on its own, with no history to smear (step 17a).
- File → Export Video… as well as the command line, as Foldscape and Antikythera have (owner,
  2026-12-08; step 17b); a sheet on the window after Antikythera's, built on the same `Movie.write`,
  so the sheet and `--video` make the same movie from the same choices
  (`theSheetMakesWhatTheCommandLineMakes`).
- While a movie is written the window holds still rather than drawing between movie frames (owner,
  2026-12-08): each frame blocks the main thread for its whole time, so a drawing window would
  run at about 3 frames a second and slow the movie down. Drawing the movie on a second renderer
  off the main thread was set aside: much more work, and two ray tracers at once is where the GPU
  hangs in `docs/bugs.md` live (step 17b).
- The time estimate from trial frames on this Mac at two sizes, not fixed per-Mac numbers, so it
  fits any Mac; the size estimate from measured rates, since a trial movie would take as long as
  the real one (step 17b).

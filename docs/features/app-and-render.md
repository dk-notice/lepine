# App window and offscreen render

## What it does

Lepine opens a window and draws it with Metal 4, up to 120 times a second (the display's refresh
rate). The `--render` command
draws one frame without a window and saves it as a PNG. For now both show only the background: a
plain dark gray, sRGB (30, 30, 32). Later steps draw the movement on top.

## How to use it

```
swift run Lepine                                         # open the window
swift run Lepine --render frame.png                      # write a 1280x800 PNG
swift run Lepine --render frame.png --size 1920x1080     # any size up to 16384x16384
```

The window opens at 1280×800 points. Closing it quits the app. If Metal 4 can't start (for
example, on a GPU without it), the window shows "Lepine can't draw:" and the reason.

`--render` anywhere on the command line switches to rendering; without it, other arguments are
ignored and the window opens. The options can come in any order. On success it prints
`Wrote <w>x<h> frame to <absolute path>` and exits with 0. An unknown or extra argument, a
missing file name, a file name starting with `--`, or a bad `--size` prints the usage and exits
with 2. If rendering or writing the file fails, it prints the reason and exits with 1. It doesn't
create folders, so `--render build/frame.png` needs `build/` to exist. The file is always a PNG
(opaque, tagged sRGB), whatever its extension.

## How it works

- `LepineMain` checks the command line. With `--render` it runs `RenderCommand`; otherwise it
  starts the SwiftUI app (`LepineApp`).
- `FrameRenderer` (Renderer module) owns the Metal 4 objects: the device, an `MTL4CommandQueue`
  and three command allocators, one per frame in flight. A shared event counts finished frames,
  so an allocator is reused only once the GPU is done with the frame that last used it.
  `renderFrame(into:drawable:)` encodes one frame into any render pass: a window's drawable or a
  texture.
- The window is an `MTKView`, wrapped for SwiftUI by `MovementView`. `WindowRenderer` passes each
  of its frames to the renderer. All windows share one `FrameRenderer`.
- Offscreen, `renderOffscreen(width:height:)` draws into a shared-memory texture, waits for the
  GPU, and returns an `OffscreenImage` (the pixel bytes). That image can write itself as a PNG
  through ImageIO.
- Metal 4 draws only into resources in a residency set the queue knows. The window adds its
  view's and layer's sets and removes them when it closes. The offscreen path adds a set holding
  its texture for one frame.
- `WatchTime` (Movement module) turns a moment and a time zone into the dial reading: seconds
  since local midnight. Nothing draws from it yet. Step 3 drives the wheels from it.

## Files

- `Sources/LepineApp/LepineMain.swift`, `LepineApp.swift`, `MovementView.swift`,
  `RenderCommand.swift`
- `Sources/Renderer/FrameRenderer.swift`, `OffscreenImage.swift`
- `Sources/Movement/WatchTime.swift`
- `Tests/RendererTests/OffscreenImageTests.swift`, `Tests/MovementTests/WatchTimeTests.swift`

## How it was checked

- `OffscreenImageTests`: a frame has the requested size, and the background comes out within 1
  of its stored sRGB value at three pixels. This checks the linear-to-sRGB round trip.
- `WatchTimeTests`: local wall-clock time, midnight, the same moment in two time zones, the day
  clocks go forward (03:30 reads 03:30 although only 2.5 hours have passed), and wrapping of
  values outside one day.
- `--render` wrote a 640×400 PNG of the expected gray, checked by looking at it. A missing file
  name and `--size 0x5` printed the usage and exited with 2 (one-off, step 1).
- The app opened a 1280×800 window titled "Lepine" with the gray background. This was checked
  with a window screenshot. With Metal API validation on (`MTL_DEBUG_LAYER=1`), neither the app
  nor the tests printed a message (one-off, step 1).
- Full screen, resizing, and a second window (File → New Window, then closing one) all worked,
  tried by hand (one-off, step 1).

## Not checked

- Frame rate: nothing measures it yet (step 8).
- Argument parsing has no test: the App module has no test target.

## Known limits

- Runs from `swift run`, not as a double-clickable `Lepine.app`. There is no icon or About
  window yet; the About window is planned for step 8.
- Errors while drawing a window frame go only to the system log.

## Decisions

- **Render targets use `bgra8Unorm_srgb`.** The GPU works in linear color, as lighting needs
  (step 7), and converts to sRGB on write. So the background is stored as sRGB bytes and
  converted to linear for the clear color (step 1).
- **`MTKView` for the window,** through its Metal 4 render pass
  (`currentMTL4RenderPassDescriptor`), rather than a hand-made `CAMetalLayer` and display link.
  It is less code, and it handles resizing and the display's refresh rate (step 1).
- **Three frames in flight,** each with its own command allocator, gated by a shared event.
  Waiting for the GPU times out after 10 seconds with an error, rather than reusing memory the
  GPU may still read (step 1).
- **No app bundle yet.** `swift run` is enough to work on it. When run without a
  bundle, the app sets itself to a regular app (Dock icon, window in front) at launch (step 1).
- **`WatchTime` is built from the wall-clock offset,** not from time elapsed since midnight, so
  the dial follows daylight-saving changes (step 1).

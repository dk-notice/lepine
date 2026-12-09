import Foundation
import MetalKit
import QuartzCore
import Movement
import Renderer
import SwiftUI
import Synchronization

/// The Metal view that fills the window, drawn by a `FrameRenderer` at Performance → Frame Rate's pace.
/// Drag to orbit, shift-drag or right-drag to pan, scroll or pinch to zoom.
struct MovementView: NSViewRepresentable {
    let renderer: FrameRenderer
    let scene: MovementScene
    let dial: Dial.Style
    let showsFrame: Bool
    let finishes: Finishes
    let lighting: Lighting
    let antialiasing: Bool
    let aperture: Aperture
    let frameRate: FrameRate
    let rayTracingPaths: RayTracingPaths
    let resolutionScaling: ResolutionScaling
    let effects: LightingEffects
    let movingLight: Bool
    let showsStatistics: Bool
    let clock: WatchClock

    func makeCoordinator() -> WindowRenderer { WindowRenderer(renderer: renderer, scene: scene) }

    func makeNSView(context: Context) -> OrbitingMTKView {
        let view = OrbitingMTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = FrameRenderer.colorPixelFormat
        view.depthStencilPixelFormat = FrameRenderer.depthPixelFormat
        view.depthStencilStorageMode = .memoryless
        // Drawn by the coordinator's display link rather than MTKView's own timer, so each frame
        // knows when it will reach the screen (`WindowRenderer.attach(to:)`).
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        // The control channel's screenshots copy the presented picture, which a framebuffer-only
        // drawable doesn't allow; it stays framebuffer-only (a little faster) without `--control`.
        // Read from the arguments: the view can be made before the channel has started.
        view.framebufferOnly = LepineMain.controlSocketPath == nil
        view.delegate = context.coordinator
        view.windowRenderer = context.coordinator
        context.coordinator.attach(to: view)
        return view
    }

    static func dismantleNSView(_ view: OrbitingMTKView, coordinator: WindowRenderer) {
        coordinator.detach()
    }

    func updateNSView(_ view: OrbitingMTKView, context: Context) {
        context.coordinator.dial = dial
        context.coordinator.showsFrame = showsFrame
        context.coordinator.finishes = finishes
        context.coordinator.lighting = lighting
        context.coordinator.antialiasing = antialiasing
        context.coordinator.aperture = aperture
        context.coordinator.frameRate = frameRate
        context.coordinator.rayTracingPaths = rayTracingPaths
        context.coordinator.resolutionScaling = resolutionScaling
        context.coordinator.effects = effects
        context.coordinator.movingLight = movingLight
        context.coordinator.clock = clock
        context.coordinator.showStatistics(showsStatistics, in: view)
    }
}

extension Notification.Name {
    /// View → Reset View: the camera of the window in front goes back to where it starts.
    static let resetView = Notification.Name("LepineResetView")
}

/// An `MTKView` that passes mouse and trackpad input to its window's camera.
final class OrbitingMTKView: MTKView {
    weak var windowRenderer: WindowRenderer?
    private var resetObserver: NSObjectProtocol?
    /// Whether this drag pans rather than orbits: decided when the button goes down, so pressing
    /// or letting go of Shift halfway doesn't switch.
    private var dragPans = false

    override func mouseDown(with event: NSEvent) {
        dragPans = event.modifierFlags.contains(.shift)
    }

    override func mouseDragged(with event: NSEvent) {
        if dragPans {
            pan(with: event)
        } else {
            // Dragging right turns the watch to the right, as if pushing its near side; dragging
            // up tilts the top away.
            windowRenderer?.camera.drag(dx: -Double(event.deltaX), dy: -Double(event.deltaY))
        }
    }

    // Handled here, not passed on: NSView's default hands a right press up to the SwiftUI host,
    // which may take the drag or show a menu.
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}

    override func rightMouseDragged(with event: NSEvent) {
        pan(with: event)
    }

    /// The movement follows the pointer: deltaY counts down the screen, so up is its negative.
    private func pan(with event: NSEvent) {
        windowRenderer?.camera.pan(right: Double(event.deltaX), up: -Double(event.deltaY),
                                   viewHeight: Double(bounds.height))
    }

    // Reset View reaches every window by notification; only the main window (the one in front,
    // whose menu was used, even while the About panel has the keyboard) acts on it. A SwiftUI
    // menu command has no direct line to an AppKit view, and the responder chain doesn't
    // reliably include this view.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let resetObserver { NotificationCenter.default.removeObserver(resetObserver) }
        resetObserver = nil
        guard window != nil else { return }
        resetObserver = NotificationCenter.default.addObserver(forName: .resetView, object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.window?.isMainWindow == true else { return }
                self.windowRenderer?.camera = .back
            }
        }
    }

    override func scrollWheel(with event: NSEvent) {
        // A trackpad sends many small precise deltas, a mouse wheel a few coarse ones.
        let perPoint = event.hasPreciseScrollingDeltas ? 0.01 : 0.1
        windowRenderer?.camera.zoom(by: exp(Double(event.scrollingDeltaY) * perPoint))
    }

    override func magnify(with event: NSEvent) {
        // exp, not 1 + magnification: always positive, however fast the pinch.
        windowRenderer?.camera.zoom(by: exp(Double(event.magnification)))
    }
}

/// The clock and this window's camera: reads the time for each frame and hands the scene at that
/// time, seen from the camera, to the renderer. Holds no drawing or watch logic of its own.
///
/// A display link paces the frames (step 11a). It says when the coming refresh will reach the
/// screen, and each frame is posed for that moment rather than for when it happens to be
/// prepared, which varies by a few milliseconds and made the balance judder (old step 8a; the
/// display link's `targetTimestamp` is there for exactly this, per Apple's documentation).
@MainActor
final class WindowRenderer: NSObject, MTKViewDelegate {
    let renderer: FrameRenderer
    let scene: MovementScene
    var camera = OrbitCamera.back
    var dial = Dial.defaultStyle
    var showsFrame = true
    var finishes = Finishes.all
    var lighting = Lighting.studio
    var antialiasing = true
    var aperture = Aperture.off
    var frameRate = FrameRate.defaultRate {
        didSet { if frameRate != oldValue { applyFrameRate() } }
    }
    var clock = WatchClock()
    /// The latest moment any window's frame has been posed for: up to a few tens of ms ahead of
    /// now. A speed change starts from there, so the picture carries on from the time already on
    /// screen rather than stepping back (at ×3600, 40 ms is 2.4 minutes; step 13c).
    static var latestPosedDate = Date.distantPast
    /// Performance → Ray Tracing Paths (step 12b).
    var rayTracingPaths = RayTracingPaths.fillGPU
    var effects = LightingEffects.all
    /// Lighting → Moving Light (step 15): whether the studio turns, and how far it has. One for
    /// every window, so they all show the studio at the same turn, as they show the same time.
    var movingLight = false
    private static var light = MovingLight()
    /// The studio's turn in the last frame drawn, which a `still` renders again.
    private var lastLightTurn: Float = 0
    /// Performance → Resolution Scaling (step 14a).
    var resolutionScaling = ResolutionScaling.defaultChoice
    /// The share of the window's width and height the coming ray-traced frame traces (step 14a):
    /// 1 unless Performance → Resolution Scaling scales it.
    private(set) var liveScale = 1.0
    /// The size Dynamic traces at, while it is chosen.
    private var resolutionBudget = ResolutionBudget()
    /// Paths a pixel set by the control channel's `samples` for measuring (step 11b), in place of
    /// Performance → Ray Tracing Paths; nil (`samples auto`) leaves it to the menu. Not kept.
    var fixedSamplesPerPixel: Int?
    /// Paths a pixel the coming ray-traced frame traces: the control channel's fixed count, or
    /// else 1 while not ray tracing.
    private(set) var liveSamplesPerPixel = Lighting.liveSamplesPerPixel
    /// How many paths fit in a frame, while Performance → Ray Tracing Paths fills the GPU.
    private var pathBudget = PathBudget()
    /// Each frame's GPU timing, for `pathBudget` and `resolutionBudget`: from Metal's handlers to
    /// the draw loop.
    private let budgetTimes = GPUTimeMailbox()
    /// The time the last frame drawn was posed for, which a `still` renders again.
    private(set) var lastPosedTime: WatchTime?
    /// This window's previous frames, for motion vectors, denoising and antialiasing.
    let history: FrameHistory = {
        let history = FrameHistory()
        history.makesScalersInBackground = true  // a new scaler would stall the window (step 14a)
        return history
    }()
    /// The statistics overlay while shown (View → Show Statistics), with what it sums up. Frame
    /// times are only gathered while it shows or the control channel is on.
    private var overlay: StatisticsOverlay?
    private var statistics = FrameStatistics()
    private let gpuTimes = GPUTimeMailbox()
    /// Whether the last failed GPU frame has been logged: once a run of failures, not every frame
    /// (when macOS stops running the app's GPU work, every frame fails).
    private let failureLog = FailureLog()
    /// The last half second's statistics, the drawable's size then, when it ended (system
    /// uptime, seconds) and the Mac's readings then, for the control channel's `stats`; nil until
    /// a period has been measured.
    private(set) var latestStatistics: (summary: FrameStatistics.Summary, drawableSize: CGSize, time: Double,
                                        readings: MacReadings.Reading)?
    /// Screenshots asked for over the control channel, each answered with the next frame drawn.
    private var pendingCaptures: [@MainActor (OffscreenImage?) -> Void] = []
    /// A `record` in progress: the next frame's number, how many it takes, and where they go.
    private var frameRecording: (next: Int, count: Int, handler: @MainActor (Int, OffscreenImage?) -> Void)?
    /// The render error last logged, so a failure repeated every frame is logged once (and again
    /// when it changes or comes back after a good frame), not 120 times a second.
    private var loggedError: String?
    private weak var view: MTKView?
    private var displayLink: CADisplayLink?
    /// While the display link is drawing a frame: when that frame will reach the screen, on the
    /// media clock (`CACurrentMediaTime`).
    private var targetTimestamp: CFTimeInterval?
    /// The display link's last gap between frames, and the screen's refresh interval.
    private var linkInterval: Double?
    private var screenInterval: Double?
    /// The control channel's `frames` check while it records (`checkFrames(for:)`).
    private var frameCheck: FrameCheckRecorder?
    /// How long after its target a frame reaches the screen, learned as frames are shown.
    private let presentationDelay = PresentationDelayMailbox()

    init(renderer: FrameRenderer, scene: MovementScene) {
        self.renderer = renderer
        self.scene = scene
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    /// Starts drawing `view` from a display link: the view's own, which follows it from screen to
    /// screen. The link holds this object until `detach()`.
    func attach(to view: MTKView) {
        self.view = view
        let link = view.displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)  // .common: frames go on while a menu is open
        displayLink = link
        applyFrameRate()
    }

    func detach() {
        displayLink?.invalidate()
        displayLink = nil
    }

    private func applyFrameRate() {
        let rate = Float(frameRate.rawValue)
        displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        // The delay differs from rate to rate (25 ms at 120 fps, 0 at 30): learn it again.
        presentationDelay.reset()
    }

    @objc private func step(_ link: CADisplayLink) {
        // While a movie is written the window holds still, showing its last frame, so the movie
        // has the GPU and the main thread to itself between events (step 17b).
        guard !VideoExport.isWriting else { return }
        targetTimestamp = link.targetTimestamp
        // As the link runs, not as the screen says it could: a 120 Hz screen may be set to 60.
        linkInterval = link.targetTimestamp - link.timestamp
        screenInterval = link.duration
        view?.draw()
        targetTimestamp = nil
    }

    /// The seconds between frames, as the display link last ran them; the chosen rate's before
    /// it has run.
    private var refreshInterval: Double {
        linkInterval.map { max($0, 1e-3) } ?? frameRate.interval
    }

    /// The gap to keep between frames on screen when the chosen rate is below the screen's; nil
    /// at the screen's own rate, where any gap kept would only make frames miss refreshes.
    private var presentationPacing: Double? {
        guard let screenInterval else { return nil }
        return frameRate.interval > screenInterval * 1.5 ? frameRate.interval : nil
    }

    /// Records `seconds` of frames and reports how well they kept up, with how long they
    /// were recorded for (the sleep may run a little long) and the frame rate they were measured
    /// at; nil if a check is already running.
    func checkFrames(for seconds: Double) async -> (report: FrameCheck.Report, elapsed: Double, rate: Int)? {
        guard frameCheck == nil else { return nil }
        let recorder = FrameCheckRecorder()
        frameCheck = recorder
        let begun = ProcessInfo.processInfo.systemUptime
        try? await Task.sleep(for: .seconds(seconds))
        recorder.stopRecording()
        frameCheck = nil
        let elapsed = ProcessInfo.processInfo.systemUptime - begun
        // The last frames' GPU times and presentations come a frame or two late.
        try? await Task.sleep(for: .milliseconds(250))
        // Read at the end: a check started just after a frame-rate change would otherwise take
        // the old rate's interval, as the link moves to the new one a frame later.
        let interval = refreshInterval
        return (recorder.report(interval: interval), elapsed, Int((1 / interval).rounded()))
    }

    private var measures: Bool { overlay != nil || LepineMain.controlSocketPath != nil }

    /// Hands the next frame this window draws, exactly as presented, to `handler`; nil if it
    /// failed on the GPU.
    func captureNextFrame(_ handler: @escaping @MainActor (OffscreenImage?) -> Void) {
        pendingCaptures.append(handler)
    }

    /// Hands the next `count` frames this window draws, exactly as presented, to `handler`, each
    /// with its number from 0 (nil for a frame that failed on the GPU); false if a recording is
    /// already running.
    func recordFrames(_ count: Int, _ handler: @escaping @MainActor (Int, OffscreenImage?) -> Void) -> Bool {
        guard frameRecording == nil, count > 0 else { return false }
        frameRecording = (0, count, handler)
        return true
    }

    /// The window's picture as a clean still: the last frame's moment, camera, size and menu
    /// settings, rendered offscreen with `samplesPerPixel` ray-traced paths a pixel (a studio-lit
    /// window gives its own lighting, supersampled), as `--render` renders stills. Blocks the
    /// window until done: seconds at full screen.
    func renderStill(samplesPerPixel: Int) throws -> OffscreenImage {
        guard let view, let time = lastPosedTime else { throw ControlError("no frame drawn yet") }
        let still: Lighting = if case .live = lighting { .rayTraced(samplesPerPixel: samplesPerPixel) } else { lighting }
        let size = view.drawableSize
        let picture = scene.scene(at: time, camera: camera.camera(aperture: aperture), dial: dial,
                                  showsFrame: showsFrame, finishes: finishes, lightTurn: lastLightTurn)
        // The window's frames still on the GPU finish first: a still tracing beside one failed
        // with it (docs/bugs.md, GPU hangs; movies wait the same way, `VideoExport`).
        renderer.waitUntilIdle()
        return try GPURetry.draw(settle: renderer.waitUntilIdle) {
            try renderer.renderOffscreen(picture, width: Int(size.width), height: Int(size.height), lighting: still,
                                         antialiasing: antialiasing, effects: effects)
        }
    }

    /// What a movie exported from this window starts from (step 17b): the last frame's moment,
    /// camera, menu settings, lighting and studio turn, and the clock's speed; nil before a frame
    /// has been drawn.
    func videoStart() -> VideoExportChoices.WindowPicture? {
        guard let time = lastPosedTime else { return nil }
        let picture = RenderCommand.Options(
            output: "", width: Movie.defaultSize.width, height: Movie.defaultSize.height,
            time: time.secondsSinceMidnight, view: camera, dial: dial, showsFrame: showsFrame, finishes: finishes,
            lighting: lighting, antialiasing: antialiasing, aperture: aperture, effects: effects,
            lightTurn: lastLightTurn)
        return VideoExportChoices.WindowPicture(picture: picture, start: time, speed: clock.speed)
    }

    func showStatistics(_ shows: Bool, in view: MTKView) {
        guard shows != (overlay != nil) else { return }
        if shows {
            let overlay = StatisticsOverlay()
            overlay.place(in: view)
            self.overlay = overlay
            if LepineMain.controlSocketPath == nil {  // otherwise it never stopped measuring
                statistics.reset()
                _ = gpuTimes.collect()  // any left from the last time it showed
            }
        } else {
            overlay?.removeFromSuperview()
            overlay = nil
        }
    }

    func draw(in view: MTKView) {
        guard !VideoExport.isWriting, let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        let start = CACurrentMediaTime()
        // Drawn outside the display link (AppKit may ask during a resize): meant for now.
        let fromLink = targetTimestamp != nil
        let target = targetTimestamp ?? start
        // Posed for when it will be seen: the target plus the delay frames have been shown with.
        let posedFor = target + presentationDelay.seconds
        let posedDate = Date(timeIntervalSinceNow: posedFor - start)
        Self.latestPosedDate = max(Self.latestPosedDate, posedDate)
        let now = clock.time(at: posedDate)
        Self.light.set(movingLight, at: posedDate)
        let lightTurn = Self.light.turn(at: posedDate)
        let recorder = frameCheck
        var timingHandler: (@Sendable (FrameTiming) -> Void)?
        let fills = chooseTracing(drawableSize: view.drawableSize)
        if measures || recorder != nil || fills {
            let mailbox = measures ? gpuTimes : nil
            let budgetMailbox = fills ? budgetTimes : nil
            let failureLog = failureLog
            timingHandler = { timing in
                // Otherwise only in Metal's own log, which doesn't name the app's frame.
                if !timing.failed {
                    failureLog.logged.store(false, ordering: .relaxed)
                } else if !failureLog.logged.exchange(true, ordering: .relaxed) {
                    NSLog("Lepine: a frame failed on the GPU (not shown; logged once while it repeats): %@",
                          timing.failure ?? "no reason given")
                }
                mailbox?.post(timing)
                budgetMailbox?.post(timing)
                recorder?.recordTiming(timing)
            }
        }
        // Added before the renderer presents it: a handler added after may miss the presentation.
        // Only a display-link frame tells the delay from a target; a frame check counts only
        // frames that were rendered (a failed one's drawable is dropped, "presented" at 0).
        let delay = fromLink ? presentationDelay : nil
        let pending = recorder.map { FrameCheckRecorder.PendingFrame(recorder: $0, posedFor: posedFor) }
        drawable.addPresentedHandler { presented in
            delay?.record(target: target, presented: presented.presentedTime)
            pending?.presented(at: presented.presentedTime)
        }
        var captureHandler: (@Sendable (OffscreenImage?) -> Void)?
        let waiting = pendingCaptures
        var handlers = waiting
        let recording = frameRecording
        if let recording {
            let number = recording.next
            handlers.append { recording.handler(number, $0) }
            frameRecording = recording.next + 1 < recording.count ? (number + 1, recording.count, recording.handler) : nil
        }
        if !handlers.isEmpty {
            pendingCaptures = []
            let all = handlers
            captureHandler = { image in
                Task { @MainActor in for handler in all { handler(image) } }
            }
        }
        do {
            try renderer.renderFrame(scene.scene(at: now, camera: camera.camera(aperture: aperture), dial: dial, showsFrame: showsFrame,
                                                 finishes: finishes, lightTurn: lightTurn),
                                     into: pass, lighting: lighting, antialiasing: antialiasing, drawable: drawable,
                                     minimumPresentationInterval: presentationPacing, history: history,
                                     liveSamplesPerPixel: liveSamplesPerPixel, liveScale: liveScale, effects: effects,
                                     timingHandler: timingHandler,
                                     captureHandler: captureHandler)
            lastPosedTime = now
            lastLightTurn = lightTurn
            if measures { updateStatistics(drawableSize: view.drawableSize) }
            recorder?.recordPreparation(CACurrentMediaTime() - start)
            pending?.markRendered()
            loggedError = nil
        } catch {
            // This frame wasn't drawn: its screenshots, and a recording's frame, wait for the next one.
            pendingCaptures = waiting + pendingCaptures
            if recording != nil { frameRecording = recording }
            let text = "\(error)"
            if text != loggedError {
                NSLog("Lepine: \(text) (logged once while it repeats)")
                loggedError = text
            }
        }
    }

    /// Sets `liveScale` and `liveSamplesPerPixel` for the coming frame, and says whether a budget
    /// is choosing either (and so needs the frame's GPU timing).
    ///
    /// The size first: Performance → Resolution Scaling, for ray tracing with the accumulation only
    /// (MetalFX's denoiser and None stay full size); Dynamic judges at one path, and holds the
    /// paths at one while it scales, so paths go before pixels and come back after them. Then the
    /// paths: the control channel's fixed count, then Performance → Ray Tracing Paths, judged at the
    /// traced size, so a new size starts it again. A frame that doesn't ray-trace starts both
    /// again, so turning ray tracing back on climbs from full size and one path.
    private func chooseTracing(drawableSize: CGSize) -> Bool {
        let timings = budgetTimes.collect()
        let now = ProcessInfo.processInfo.systemUptime
        let width = Int(drawableSize.width), height = Int(drawableSize.height)
        let scalable = lighting == .live(.accumulation)
        let dynamic = scalable && resolutionScaling == .dynamic
        if dynamic {
            for timing in timings { resolutionBudget.record(timing, at: now) }
            liveScale = resolutionBudget.update(at: now, interval: refreshInterval, width: width, height: height,
                                                paths: liveSamplesPerPixel)
        } else {
            resolutionBudget.restart()
            liveScale = scalable ? resolutionScaling.fixedScale ?? 1 : 1
        }
        guard case .live = lighting, fixedSamplesPerPixel == nil, rayTracingPaths == .fillGPU,
              !(dynamic && liveScale < 1) else {
            pathBudget.restart()
            liveSamplesPerPixel = fixedSamplesPerPixel ?? 1
            return dynamic
        }
        for timing in timings { pathBudget.record(timing, at: now) }
        let traced = liveScale < 1 ? FrameRenderer.tracedSize(width: width, height: height, scale: liveScale)
            : SIMD2(width, height)
        liveSamplesPerPixel = pathBudget.update(at: now, interval: refreshInterval, width: traced.x, height: traced.y)
        return true
    }

    private func updateStatistics(drawableSize: CGSize) {
        for timing in gpuTimes.collect() { statistics.recordTiming(timing) }
        let now = ProcessInfo.processInfo.systemUptime
        if let summary = statistics.recordFrame(at: now) {
            MacReadings.shared.refresh()  // arrives in the background, for the next period
            var readings = MacReadings.shared.latest
            readings.gpuMemory = renderer.device.currentAllocatedSize
            latestStatistics = (summary, drawableSize, now, readings)
            overlay?.text = StatisticsOverlay.text(for: summary, lighting: lighting, paths: liveSamplesPerPixel,
                                                   scale: liveScale, antialiasing: antialiasing,
                                                   aperture: aperture, drawableSize: drawableSize,
                                                   readings: readings)
        }
    }
}

/// Whether the last failed GPU frame has been logged, shared with Metal's handlers (any thread).
final class FailureLog: Sendable {
    let logged = Atomic<Bool>(false)
}

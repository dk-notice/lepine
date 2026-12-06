import Foundation
import MetalKit
import Movement
import Renderer
import SwiftUI

/// The Metal view that fills the window, drawn by a `FrameRenderer` on every display refresh.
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
    let showsStatistics: Bool
    let clock: WatchClock

    func makeCoordinator() -> WindowRenderer { WindowRenderer(renderer: renderer, scene: scene) }

    func makeNSView(context: Context) -> OrbitingMTKView {
        let view = OrbitingMTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = FrameRenderer.colorPixelFormat
        view.depthStencilPixelFormat = FrameRenderer.depthPixelFormat
        view.depthStencilStorageMode = .memoryless
        view.preferredFramesPerSecond = 120
        view.delegate = context.coordinator
        view.windowRenderer = context.coordinator
        return view
    }

    func updateNSView(_ view: OrbitingMTKView, context: Context) {
        context.coordinator.dial = dial
        context.coordinator.showsFrame = showsFrame
        context.coordinator.finishes = finishes
        context.coordinator.lighting = lighting
        context.coordinator.antialiasing = antialiasing
        context.coordinator.aperture = aperture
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
    var clock = WatchClock()
    /// This window's previous frames, for motion vectors, denoising and antialiasing.
    let history = FrameHistory()
    /// The statistics overlay while shown (View → Show Statistics), with what it sums up. Frame
    /// times are only gathered while it shows.
    private var overlay: StatisticsOverlay?
    private var statistics = FrameStatistics()
    private let gpuTimes = GPUTimeMailbox()
    /// The render error last logged, so a failure repeated every frame is logged once (and again
    /// when it changes or comes back after a good frame), not 120 times a second.
    private var loggedError: String?

    init(renderer: FrameRenderer, scene: MovementScene) {
        self.renderer = renderer
        self.scene = scene
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func showStatistics(_ shows: Bool, in view: MTKView) {
        guard shows != (overlay != nil) else { return }
        if shows {
            let overlay = StatisticsOverlay()
            overlay.place(in: view)
            self.overlay = overlay
            statistics.reset()
            _ = gpuTimes.collect()  // any left from the last time it showed
        } else {
            overlay?.removeFromSuperview()
            overlay = nil
        }
    }

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        let now = clock.time(at: Date())
        var gpuTimeHandler: (@Sendable (Double) -> Void)?
        if overlay != nil {
            let mailbox = gpuTimes
            gpuTimeHandler = { mailbox.post($0) }
        }
        do {
            try renderer.renderFrame(scene.scene(at: now, camera: camera.camera(aperture: aperture), dial: dial, showsFrame: showsFrame,
                                                 finishes: finishes),
                                     into: pass, lighting: lighting, antialiasing: antialiasing, drawable: drawable,
                                     history: history,
                                     gpuTimeHandler: gpuTimeHandler)
            if let overlay { updateStatistics(overlay, drawableSize: view.drawableSize) }
            loggedError = nil
        } catch {
            let text = "\(error)"
            if text != loggedError {
                NSLog("Lepine: \(text) (logged once while it repeats)")
                loggedError = text
            }
        }
    }

    private func updateStatistics(_ overlay: StatisticsOverlay, drawableSize: CGSize) {
        for time in gpuTimes.collect() { statistics.recordGPUTime(time) }
        if let summary = statistics.recordFrame(at: ProcessInfo.processInfo.systemUptime) {
            overlay.text = StatisticsOverlay.text(for: summary, lighting: lighting, antialiasing: antialiasing,
                                                  aperture: aperture, drawableSize: drawableSize)
        }
    }
}

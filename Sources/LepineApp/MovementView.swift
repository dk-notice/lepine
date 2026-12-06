import Foundation
import MetalKit
import Movement
import Renderer
import SwiftUI

/// The Metal view that fills the window, drawn by a `FrameRenderer` on every display refresh.
/// Drag to orbit, scroll or pinch to zoom.
struct MovementView: NSViewRepresentable {
    let renderer: FrameRenderer
    let scene: MovementScene
    let dial: Dial.Style
    let showsFrame: Bool
    let lighting: Lighting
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
        context.coordinator.lighting = lighting
        context.coordinator.clock = clock
    }
}

/// An `MTKView` that passes mouse and trackpad input to its window's camera.
final class OrbitingMTKView: MTKView {
    weak var windowRenderer: WindowRenderer?

    override func mouseDragged(with event: NSEvent) {
        // Dragging right turns the watch to the right, as if pushing its near side; dragging up
        // tilts the top away.
        windowRenderer?.camera.drag(dx: -Double(event.deltaX), dy: -Double(event.deltaY))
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
    var lighting = Lighting.studio
    var clock = WatchClock()
    /// This window's previous frame, for ray tracing's motion vectors and denoising.
    let history = FrameHistory()

    init(renderer: FrameRenderer, scene: MovementScene) {
        self.renderer = renderer
        self.scene = scene
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        let now = clock.time(at: Date())
        do {
            try renderer.renderFrame(scene.scene(at: now, camera: camera.camera, dial: dial, showsFrame: showsFrame),
                                     into: pass, lighting: lighting, drawable: drawable, history: history)
        } catch {
            NSLog("Lepine: \(error)")
        }
    }
}

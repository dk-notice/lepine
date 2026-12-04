import MetalKit
import Renderer
import SwiftUI

/// The Metal view that fills the window, drawn by a `FrameRenderer` on every display refresh.
struct MovementView: NSViewRepresentable {
    let renderer: FrameRenderer

    func makeCoordinator() -> WindowRenderer { WindowRenderer(renderer: renderer) }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = FrameRenderer.colorPixelFormat
        view.preferredFramesPerSecond = 120
        view.delegate = context.coordinator
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}

    static func dismantleNSView(_ view: MTKView, coordinator: WindowRenderer) {
        coordinator.detach(from: view)
    }
}

/// Hands each window frame to the renderer. Holds no drawing logic of its own.
@MainActor
final class WindowRenderer: NSObject, MTKViewDelegate {
    let renderer: FrameRenderer

    init(renderer: FrameRenderer) {
        self.renderer = renderer
    }

    /// The view's drawables and its layer's must be resident for Metal 4 to draw into them.
    func attach(to view: MTKView) {
        renderer.addResidencySet(view.residencySet)
        if let layer = view.layer as? CAMetalLayer {
            renderer.addResidencySet(layer.residencySet)
        }
    }

    /// The renderer is shared by every window: a closed window's sets must leave its queue.
    func detach(from view: MTKView) {
        renderer.removeResidencySet(view.residencySet)
        if let layer = view.layer as? CAMetalLayer {
            renderer.removeResidencySet(layer.residencySet)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pass = view.currentMTL4RenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        do {
            try renderer.renderFrame(into: pass, drawable: drawable)
        } catch {
            NSLog("Lepine: \(error)")
        }
    }
}

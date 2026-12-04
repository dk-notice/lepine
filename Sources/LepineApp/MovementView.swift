import MetalKit
import Renderer
import SwiftUI

/// The Metal view that fills the window, drawn by a `FrameRenderer` on every display refresh.
struct MovementView: NSViewRepresentable {
    func makeCoordinator() -> WindowRenderer { WindowRenderer() }

    func makeNSView(context: Context) -> MTKView {
        let coordinator = context.coordinator
        let view = MTKView(frame: .zero, device: coordinator.renderer?.device)
        view.colorPixelFormat = FrameRenderer.colorPixelFormat
        view.preferredFramesPerSecond = 120
        view.delegate = coordinator
        coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}
}

/// Hands each window frame to the renderer. Holds no drawing logic of its own.
@MainActor
final class WindowRenderer: NSObject, MTKViewDelegate {
    let renderer: FrameRenderer?

    override init() {
        do {
            renderer = try FrameRenderer()
        } catch {
            renderer = nil
            NSLog("Lepine: \(error)")
        }
        super.init()
    }

    /// The view's drawables and its layer's must be resident for Metal 4 to draw into them.
    func attach(to view: MTKView) {
        guard let renderer else { return }
        renderer.addResidencySet(view.residencySet)
        if let layer = view.layer as? CAMetalLayer {
            renderer.addResidencySet(layer.residencySet)
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let renderer,
              let pass = view.currentMTL4RenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        do {
            try renderer.renderFrame(into: pass, drawable: drawable)
        } catch {
            NSLog("Lepine: \(error)")
        }
    }
}

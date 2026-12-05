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
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}
}

/// Hands each window frame to the renderer. Holds no drawing logic of its own.
@MainActor
final class WindowRenderer: NSObject, MTKViewDelegate {
    let renderer: FrameRenderer

    init(renderer: FrameRenderer) {
        self.renderer = renderer
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        do {
            try renderer.renderFrame(into: pass, drawable: drawable)
        } catch {
            NSLog("Lepine: \(error)")
        }
    }
}

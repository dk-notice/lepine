import Foundation
import MetalKit
import Movement
import Renderer
import SwiftUI

/// The Metal view that fills the window, drawn by a `FrameRenderer` on every display refresh.
struct MovementView: NSViewRepresentable {
    let renderer: FrameRenderer
    let scene: MovementScene

    func makeCoordinator() -> WindowRenderer { WindowRenderer(renderer: renderer, scene: scene) }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = FrameRenderer.colorPixelFormat
        view.depthStencilPixelFormat = FrameRenderer.depthPixelFormat
        view.depthStencilStorageMode = .memoryless
        view.preferredFramesPerSecond = 120
        view.delegate = context.coordinator
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}
}

/// The clock: reads the time for each window frame and hands the scene at that time to the
/// renderer. Holds no drawing or watch logic of its own.
@MainActor
final class WindowRenderer: NSObject, MTKViewDelegate {
    let renderer: FrameRenderer
    let scene: MovementScene

    init(renderer: FrameRenderer, scene: MovementScene) {
        self.renderer = renderer
        self.scene = scene
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        let now = WatchTime(date: Date(), timeZone: .current)
        do {
            try renderer.renderFrame(scene.scene(at: now), into: pass, drawable: drawable)
        } catch {
            NSLog("Lepine: \(error)")
        }
    }
}

import AppKit
import Renderer
import SwiftUI

/// The window app: one window showing the movement.
struct LepineApp: App {
    /// The window's size on first launch, in points; also `--render`'s default size in pixels.
    nonisolated static let defaultSize = (width: 1280, height: 800)

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    /// One renderer and one scene, shared by every window. Created once; if Metal can't start,
    /// the window says why instead of staying blank.
    private let drawing = Result { () throws -> (FrameRenderer, MovementScene) in
        let renderer = try FrameRenderer()
        return (renderer, try MovementScene(renderer: renderer))
    }

    var body: some Scene {
        WindowGroup("Lepine") {
            switch drawing {
            case .success(let (renderer, scene)):
                MovementView(renderer: renderer, scene: scene)
                    .ignoresSafeArea()
            case .failure(let error):
                Text("Lepine can't draw: \(String(describing: error))")
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .defaultSize(width: CGFloat(Self.defaultSize.width), height: CGFloat(Self.defaultSize.height))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Run from `swift run` there is no app bundle, so macOS would treat Lepine as a
        // background tool: no Dock icon and the window behind the terminal. Make it a normal app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

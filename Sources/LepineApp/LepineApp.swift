import AppKit
import SwiftUI

/// The window app: one window showing the movement.
struct LepineApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        WindowGroup("Lepine") {
            MovementView()
                .ignoresSafeArea()
        }
        .defaultSize(width: 1280, height: 800)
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

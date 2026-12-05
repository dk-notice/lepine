import AppKit
import Movement
import Renderer
import SwiftUI

/// The window app: one window showing the movement, a View → Dial menu choosing the dial, View →
/// Frame showing or hiding the plates and bridges, and a View → Speed menu for slow motion.
struct LepineApp: App {
    /// The window's size on first launch, in points; also `--render`'s default size in pixels.
    nonisolated static let defaultSize = (width: 1280, height: 800)

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    /// The dial drawn in every window, kept between launches (in the app's user defaults).
    @AppStorage("dialStyle") private var dial = Dial.defaultStyle
    /// Whether the plates and bridges are drawn: on by default; off shows the bare train, which
    /// the bridges mostly cover from the back. Kept between launches.
    @AppStorage("showsFrame") private var showsFrame = true
    /// Real time or slow motion, one clock for every window so they all show the same time. Not
    /// kept between launches: Lepine always opens showing the real time.
    @State private var clock = WatchClock()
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
                MovementView(renderer: renderer, scene: scene, dial: dial, showsFrame: showsFrame, clock: clock)
                    .ignoresSafeArea()
            case .failure(let error):
                Text("Lepine can't draw: \(String(describing: error))")
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .defaultSize(width: CGFloat(Self.defaultSize.width), height: CGFloat(Self.defaultSize.height))
        .commands {
            // In the View menu, above the full-screen item: submenus with a check by the choice shown.
            CommandGroup(before: .toolbar) {
                Picker("Dial", selection: $dial) {
                    Text("Ring (Open Center)").tag(Dial.Style.ring)
                    Text("Full").tag(Dial.Style.full)
                    Text("None").tag(Dial.Style.none)
                }
                Toggle("Frame", isOn: $showsFrame)
                Picker("Speed", selection: Binding(get: { clock.speed }, set: { clock.setSpeed($0, at: Date()) })) {
                    Text("Real Time").tag(WatchClock.Speed.realTime)
                    Text("1/10 Speed").tag(WatchClock.Speed.tenth)
                    Text("1/100 Speed").tag(WatchClock.Speed.hundredth)
                }
            }
        }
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

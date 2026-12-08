import AppKit

/// The Lepine window that menu commands and the control channel act on: the main window (the one
/// in front), else the first one on screen, else any, even minimized or on another Space.
@MainActor
enum FrontWindow {
    static func find() throws(ControlError) -> (window: NSWindow, renderer: WindowRenderer) {
        let windows = NSApp.windows
        let ordered = windows.filter(\.isMainWindow) + windows.filter { !$0.isMainWindow && $0.isVisible }
            + windows.filter { !$0.isMainWindow && !$0.isVisible }
        for window in ordered {
            if let view = window.contentView.flatMap(movementView(in:)), let renderer = view.windowRenderer {
                return (window, renderer)
            }
        }
        throw ControlError("no Lepine window open")
    }

    private static func movementView(in view: NSView) -> OrbitingMTKView? {
        if let view = view as? OrbitingMTKView { return view }
        for subview in view.subviews {
            if let found = movementView(in: subview) { return found }
        }
        return nil
    }
}

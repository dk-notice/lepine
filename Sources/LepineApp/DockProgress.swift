import AppKit

/// The Dock icon with a progress bar across its bottom while a movie is written (step 17b), so a
/// long export can be watched from another app. Foldscape's `DockProgress` (MIT, same owner).
@MainActor
enum DockProgress {
    /// 0…1 shows the bar; nil puts the plain icon back.
    static func show(_ fraction: Double?) {
        // No app in the tests, which write movies without one.
        guard let tile = NSApp?.dockTile else { return }
        if let fraction {
            let view = (tile.contentView as? BarView) ?? BarView(frame: NSRect(origin: .zero, size: tile.size))
            view.fraction = fraction
            tile.contentView = view
        } else {
            tile.contentView = nil
        }
        tile.display()
    }

    /// The fraction in steps of half a percent: the bar is a few dozen pixels long, and redrawing
    /// the icon for every frame of a quick movie is wasted work.
    static func step(_ fraction: Double) -> Int { Int(fraction * 200) }

    private final class BarView: NSView {
        var fraction = 0.0

        override func draw(_ dirtyRect: NSRect) {
            NSApp.applicationIconImage.draw(in: bounds)
            let track = NSRect(x: bounds.width * 0.1, y: bounds.height * 0.08,
                               width: bounds.width * 0.8, height: bounds.height * 0.1)
            NSColor.black.withAlphaComponent(0.6).setFill()
            NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2).fill()
            var bar = track.insetBy(dx: 2, dy: 2)
            bar.size.width *= min(max(fraction, 0), 1)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
        }
    }
}

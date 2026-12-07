import AppKit

/// Lepine → About Lepine: macOS's standard About panel, given the version and the credits
/// explicitly, so it reads the same from `swift run` (no app bundle) as from `build/Lepine.app`.
enum AboutPanel {
    /// The version the panel shows. `scripts/make-app.sh` reads it from this line into the app's
    /// Info.plist, so it is written in one place only.
    static let version = "1.1"

    /// What Lepine is, and where its outside material came from (the README's credits; every
    /// source and its license: `ASSETS.md`). Markdown, so the links can be clicked.
    static let creditsMarkdown = """
        An open ETA 6497 pocket-watch movement, every wheel turning at its true speed and the \
        hands showing the time.

        Layout and sizes measured from Steen Winther's ETA 6497-1 model on GrabCAD. Gear-train \
        tooth counts from [horology-student.org](http://horology-student.org/movements/modern-eta-and-clones/unitas-eta-6497-6498/); \
        motion works confirmed by a [Watch Repair Talk](https://www.watchrepairtalk.com/topic/29282-diagram-for-6497-motion-works/) diagram.

        Studio lighting: "Studio Small 09" by Sergej Majboroda, [Poly Haven](https://polyhaven.com/a/studio_small_09), CC0. \
        Materials after Google's [Filament](https://google.github.io/filament/Filament.md.html).

        Inspired by glclock and by Bartosz Ciechanowski's [Mechanical Watch](https://ciechanow.ski/mechanical-watch/).

        [github.com/dk-notice/lepine](https://github.com/dk-notice/lepine)
        """

    /// The credits as the panel shows them: small, centered, in the label color so they read in
    /// dark mode (Markdown alone would give black Helvetica). Paragraphs are kept apart by a
    /// blank line, which `inlineOnlyPreservingWhitespace` leaves in the text.
    static func credits() -> NSAttributedString {
        let parsed = (try? AttributedString(
            markdown: creditsMarkdown,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(creditsMarkdown)
        let text = NSMutableAttributedString(parsed)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        text.addAttributes([.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                            .foregroundColor: NSColor.labelColor,
                            .paragraphStyle: paragraph],
                           range: NSRange(location: 0, length: text.length))
        return text
    }

    @MainActor static func show() {
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Lepine",
            .applicationVersion: version,
            // An empty build number, so the panel shows "Version 1.1" rather than "Version 1.1 (1)".
            .version: "",
            .credits: credits(),
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 dk-notice. MIT License.",
        ])
        NSApp.activate()
    }
}

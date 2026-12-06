import AppKit
import Foundation
import Testing
@testable import LepineApp

/// The About panel's credits: written as Markdown, shown as text with clickable links.
@Suite struct AboutPanelTests {
    /// A slip in the Markdown (an unclosed bracket, say) would show the raw `[text](url)` in the
    /// panel, or parsing could fail and fall back to the plain source: either way the panel's text
    /// would still hold "](". Each link written must arrive as a link.
    @Test func everyCreditLinkCanBeClicked() {
        let credits = AboutPanel.credits()
        #expect(!credits.string.contains("]("))
        var links: [URL] = []
        credits.enumerateAttribute(.link, in: NSRange(location: 0, length: credits.length)) { value, _, _ in
            if let url = value as? URL { links.append(url) }
        }
        let written = AboutPanel.creditsMarkdown.components(separatedBy: "](").count - 1
        #expect(links.count == written)
        #expect(written > 0)
    }

    /// Paragraphs stay apart: the blank lines between them survive the parsing.
    @Test func creditsKeepTheirParagraphs() {
        #expect(AboutPanel.credits().string.contains("\n\n"))
    }
}

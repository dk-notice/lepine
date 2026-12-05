import CoreText
import Testing
@testable import Geometry

/// Text from the system font: the font is found, glyphs come out at the asked size, and holes
/// (the inside of a "0") are holes.
@Suite struct LetteringTests {
    @Test func timesNewRomanIsInstalled() {
        let font = CTFontCreateWithName(Lettering.fontName as CFString, 12, nil)
        #expect(CTFontCopyFamilyName(font) as String == Lettering.fontName)
    }

    @Test func capitalStandsAtTheAskedHeightOnTheBaseline() throws {
        let outline = try #require(Lettering.outlines(of: "I", capHeight: 2).first)
        let ys = outline.outer.map(\.y)
        #expect(abs(ys.min()!) < 0.01)
        #expect(abs(ys.max()! - 2) < 0.01)
    }

    @Test func textIsCenteredOnZero() {
        let xs = Lettering.outlines(of: "XII", capHeight: 2).flatMap(\.outer).map(\.x)
        #expect(abs(xs.min()! + xs.max()!) < 0.1)
    }

    @Test func digitsWithCountersHaveHoles() {
        let ten = Lettering.outlines(of: "10", capHeight: 1)
        #expect(ten.count == 2)
        #expect(ten.map(\.holes.count).sorted() == [0, 1])
        let eight = Lettering.outlines(of: "8", capHeight: 1)
        #expect(eight.count == 1 && eight[0].holes.count == 2)
    }
}

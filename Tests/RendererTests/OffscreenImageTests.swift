import Testing
@testable import Renderer

@Suite struct OffscreenImageTests {
    @Test func offscreenFrameHasTheRequestedSize() throws {
        let image = try FrameRenderer().renderOffscreen(width: 320, height: 200)
        #expect(image.width == 320)
        #expect(image.height == 200)
        #expect(image.bgraBytes.count == 320 * 200 * 4)
    }

    /// The background goes through linear color and back to sRGB; it must come out as stored.
    @Test func backgroundComesOutInItsSRGBColor() throws {
        let image = try FrameRenderer().renderOffscreen(width: 64, height: 48)
        let expected = FrameRenderer.backgroundSRGB
        for (x, y) in [(0, 0), (63, 47), (32, 24)] {
            let p = image.pixel(x: x, y: y)
            #expect(abs(Int(p.red) - Int(expected.red)) <= 1)
            #expect(abs(Int(p.green) - Int(expected.green)) <= 1)
            #expect(abs(Int(p.blue) - Int(expected.blue)) <= 1)
            #expect(p.alpha == 255)
        }
    }
}

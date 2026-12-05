import Testing
@testable import LepineApp
import Movement

/// `--render`'s command line: the dial option and its default.
@Suite struct RenderCommandTests {
    @Test func dialDefaultsToTheRing() throws {
        let options = try #require(RenderCommand.parse(["--render", "a.png"]))
        #expect(options.dial == .ring)
    }

    @Test(arguments: Dial.Style.allCases)
    func dialTakesEachStyleByName(style: Dial.Style) throws {
        let options = try #require(RenderCommand.parse(["--render", "a.png", "--dial", style.rawValue]))
        #expect(options.dial == style)
    }

    @Test func dialRefusesAnUnknownOrMissingStyle() {
        #expect(RenderCommand.parse(["--render", "a.png", "--dial", "glass"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--dial"]) == nil)
    }
}

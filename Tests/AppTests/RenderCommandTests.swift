import Testing
@testable import LepineApp
import Movement

/// `--render`'s command line: the dial, view and frame options and their defaults.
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

    @Test func viewTakesEachPresetByName() throws {
        for (name, camera) in [("dial", OrbitCamera.dial), ("back", .back), ("back-flat", .backFlat)] {
            let options = try #require(RenderCommand.parse(["--render", "a.png", "--view", name]))
            #expect(options.view == camera, "\(name)")
        }
        #expect(RenderCommand.parse(["--render", "a.png", "--view", "side"]) == nil)
    }

    @Test func frameIsShownUnlessTurnedOff() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).showsFrame)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--frame", "on"])).showsFrame)
        #expect(try !#require(RenderCommand.parse(["--render", "a.png", "--frame", "off"])).showsFrame)
        #expect(RenderCommand.parse(["--render", "a.png", "--frame", "maybe"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--frame"]) == nil)
    }
}

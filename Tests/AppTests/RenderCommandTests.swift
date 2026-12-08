import Testing
@testable import LepineApp
import Movement
import Renderer

/// `--render`'s command line: the dial, view, frame and lighting options and their defaults.
@Suite struct RenderCommandTests {
    /// `--antialiasing`: on by default, `on` or `off`; anything else, or nothing, is refused.
    @Test func antialiasingIsOnUnlessTurnedOff() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).antialiasing)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--antialiasing", "on"])).antialiasing)
        #expect(try !#require(RenderCommand.parse(["--render", "a.png", "--antialiasing", "off"])).antialiasing)
        #expect(RenderCommand.parse(["--render", "a.png", "--antialiasing", "yes"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--antialiasing"]) == nil)
    }

    /// `--depth-of-field`: off by default, as in the window; `off`, `f/16`, `f/8` or `f/4`, which
    /// reach the camera as its f-number; anything else, or nothing, is refused.
    @Test func depthOfFieldIsOffUnlessAsked() throws {
        let plain = try #require(RenderCommand.parse(["--render", "a.png"]))
        #expect(plain.aperture == .off)
        #expect(plain.view.camera(aperture: plain.aperture).fNumber == nil)
        let f8 = try #require(RenderCommand.parse(["--render", "a.png", "--depth-of-field", "f/8"]))
        #expect(f8.view.camera(aperture: f8.aperture).fNumber == 8)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--depth-of-field", "off"])).aperture == .off)
        #expect(RenderCommand.parse(["--render", "a.png", "--depth-of-field", "8"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--depth-of-field"]) == nil)
    }

    /// `--finishes`: all by default, `none`, or names joined by commas; anything else is refused.
    @Test func finishesTakeAllNoneOrNames() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).finishes == .all)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--finishes", "all"])).finishes == .all)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--finishes", "none"])).finishes == [])
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--finishes", "perlage"])).finishes == .perlage)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--finishes", "cotes,graining"])).finishes
            == [.cotesDeGeneve, .circularGraining])
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--finishes", "bluing"])).finishes == .bluing)
        for bad in ["shiny", "cotes,", "cotes,,perlage", ""] {
            #expect(RenderCommand.parse(["--render", "a.png", "--finishes", bad]) == nil, "\(bad)")
        }
        #expect(RenderCommand.parse(["--render", "a.png", "--finishes"]) == nil)
    }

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

    @Test func stillsAreRayTracedUnlessTurnedOff() throws {
        let still = Lighting.rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel)
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).lighting == still)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "on"])).lighting == still)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "off"])).lighting
            == .studioWithOcclusion)
        #expect(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "yes"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--ray-tracing"]) == nil)
    }

    /// Without ray tracing the picture has ambient occlusion unless `--ambient-occlusion off`
    /// (the plain step 7a light); the option means nothing with ray tracing, so it is refused there.
    @Test func ambientOcclusionCanBeTurnedOffWithoutRayTracing() throws {
        let off = ["--render", "a.png", "--ray-tracing", "off"]
        #expect(try #require(RenderCommand.parse(off + ["--ambient-occlusion", "on"])).lighting == .studioWithOcclusion)
        #expect(try #require(RenderCommand.parse(off + ["--ambient-occlusion", "off"])).lighting == .studio)
        #expect(RenderCommand.parse(off + ["--ambient-occlusion", "maybe"]) == nil)
        #expect(RenderCommand.parse(off + ["--ambient-occlusion"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--ambient-occlusion", "off"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "window", "--ambient-occlusion", "on"]) == nil)
    }

    /// `--reflections off` (shadows alone) and `--lamp-shadows off` change what the lighting adds;
    /// both default to on. Reflections of other parts mean nothing without ray tracing, so that one
    /// is refused there; the lamps cast shadows either way (step 13b-1: shadow maps).
    @Test func lightingEffectsAreOnUnlessTurnedOff() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).effects == .all)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--reflections", "off"])).effects
                == LightingEffects(reflections: false))
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "window", "--lamp-shadows", "off"]))
                    .effects == LightingEffects(lampShadows: false))
        #expect(RenderCommand.parse(["--render", "a.png", "--reflections", "maybe"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--lamp-shadows"]) == nil)
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "off", "--lamp-shadows", "off"]))
                    .effects == LightingEffects(lampShadows: false))
        #expect(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "off", "--reflections", "off"]) == nil)
    }

    /// `--light-turn` turns the studio by that many degrees (step 15), 0 by default; it takes a
    /// plain number, negative or with a fraction, up to ten turns either way.
    @Test func lightTurnIsInDegrees() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png"])).lightTurn == 0)
        let turned = try #require(RenderCommand.parse(["--render", "a.png", "--light-turn", "90"]))
        #expect(abs(turned.lightTurn - .pi / 2) < 1e-6)
        let back = try #require(RenderCommand.parse(["--render", "a.png", "--light-turn", "-12.5"]))
        #expect(abs(back.lightTurn + 12.5 * .pi / 180) < 1e-6)
        for bad in ["", "ninety", "1e2", "+90", "nan", "3601"] {
            #expect(RenderCommand.parse(["--render", "a.png", "--light-turn", bad]) == nil, "\(bad)")
        }
        #expect(RenderCommand.parse(["--render", "a.png", "--light-turn"]) == nil)
    }

    @Test func samplesSetHowManyPathsEachPixelAverages() throws {
        let options = try #require(RenderCommand.parse(["--render", "a.png", "--samples", "32"]))
        #expect(options.lighting == .rayTraced(samplesPerPixel: 32))
        for bad in ["0", "-4", "+4", "many", "20000"] {
            #expect(RenderCommand.parse(["--render", "a.png", "--samples", bad]) == nil)
        }
        #expect(RenderCommand.parse(["--render", "a.png", "--samples"]) == nil)
    }

    /// `--ray-tracing window` renders as the window does, accumulated unless `--denoiser` picks
    /// MetalFX or none; `--denoiser` takes only those three names, and only with `window`.
    @Test func windowRayTracingTakesADenoiser() throws {
        #expect(try #require(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "window"])).lighting
            == .live(.accumulation))
        for denoiser in LiveDenoiser.allCases {
            let options = try #require(RenderCommand.parse(
                ["--render", "a.png", "--ray-tracing", "window", "--denoiser", denoiser.rawValue]))
            #expect(options.lighting == .live(denoiser))
        }
        #expect(RenderCommand.parse(["--render", "a.png", "--ray-tracing", "window", "--denoiser", "off"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--denoiser", "none"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--denoiser"]) == nil)
    }

    /// `--scaling 50` or `33` traces a window run smaller for MetalFX to enlarge (step 14a); full
    /// size by default or with `off`. Window frames with the accumulation only, and not Dynamic,
    /// which needs a running window.
    @Test func scalingTracesAWindowRunSmaller() throws {
        func scale(_ arguments: [String]) -> Double? {
            RenderCommand.parse(["--render", "a.png", "--ray-tracing", "window"] + arguments)?.liveScale
        }
        #expect(scale([]) == 1)
        #expect(scale(["--scaling", "off"]) == 1)
        #expect(scale(["--scaling", "50"]) == 0.5)
        #expect(scale(["--scaling", "33"]) == 1.0 / 3)
        #expect(scale(["--scaling", "dynamic"]) == nil)
        #expect(scale(["--scaling", "70"]) == nil)
        #expect(scale(["--scaling", "50", "--denoiser", "metalFX"]) == nil)
        #expect(RenderCommand.parse(["--render", "a.png", "--scaling", "50"]) == nil)
    }
}

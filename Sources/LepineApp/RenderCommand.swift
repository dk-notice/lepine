import Foundation
import Movement
import Renderer

/// `Lepine --render <file.png> [--size <width>x<height>] [--time HH:MM:SS] [--view dial|back|back-flat]
/// [--dial ring|full|none] [--frame on|off] [--ray-tracing on|off|window] [--denoiser accumulation|metalFX|none]
/// [--ambient-occlusion on|off] [--samples <count>] [--finishes all|none|<names>] [--antialiasing on|off]
/// [--depth-of-field off|f/16|f/8|f/4] [--reflections on|off] [--lamp-shadows on|off] [--scaling off|50|33] [--light-turn <degrees>]`: renders one frame offscreen and writes it as a PNG. The main way to check a visible change without a
/// window (docs/howto.md). Without `--time` it shows the current local time; without `--view`,
/// the back, as the window opens; without `--dial`, the ring dial (`Dial.defaultStyle`), and
/// without `--frame`, the plates and bridges, whatever the window's settings. It is ray-traced
/// unless `--ray-tracing off` (no ray tracing: ambient occlusion), at `Lighting.stillSamplesPerPixel` samples a
/// pixel unless `--samples` says otherwise. `--ray-tracing window` renders as the window does
/// (`Lighting.live`): a run of `windowFrames` frames, 1/120 s of watch time apart and ending at
/// the time asked for, through one `FrameHistory`, cleaned up by `--denoiser` (accumulation unless
/// it says `metalFX` or `none`); it writes
/// the last and prints the GPU time per frame, a debugging aid for the frame rate. `--ray-tracing off`
/// is also how the window draws with ray tracing off, so it renders and times the same run, with
/// screen-space ambient occlusion unless `--ambient-occlusion off` (the plain step 7a look).
/// `--finishes` picks the machined finishes drawn and whether steel is blued: `all` (the
/// default), `none`, or names from `cotes`, `perlage`, `graining` and `bluing` joined by commas.
/// `--antialiasing off` leaves edges jagged, for comparison: on by default, a still is supersampled
/// and a run of window frames antialiased over time, as the window does (step 7d-1).
/// `--reflections off` draws ray-traced shadows alone (Lighting → Ray Tracing → Shadows) and
/// `--lamp-shadows off` leaves out the lamps' cast shadows: the shadow rays aimed at the studio's
/// lamps (step 13a), or without ray tracing the shadow maps (step 13b-1). `--reflections` needs ray
/// tracing.
/// `--depth-of-field` blurs what is nearer or farther than the movement's center, as a lens at that
/// f-number would (step 7d-2); off by default, as in the window.
/// `--scaling 50` or `33` traces `--ray-tracing window`'s frames (with the accumulation) at that share
/// of the width and height and has MetalFX enlarge them, as Performance → Resolution Scaling does
/// (step 14a); off (full size) by default.
/// `--light-turn` turns the studio that many degrees about the movement's axis, clockwise seen from
/// the dial, as Lighting → Moving Light does over time (step 15); 0 by default.
enum RenderCommand {
    static let usage = "usage: Lepine --render <file.png> [--size <width>x<height>] [--time HH:MM:SS[.fff]] [--view dial|back|back-flat] [--dial ring|full|none] [--frame on|off] [--ray-tracing on|off|window] [--denoiser accumulation|metalFX|none] [--ambient-occlusion on|off] [--samples <count>] [--finishes all|none|cotes,perlage,graining,bluing] [--antialiasing on|off] [--depth-of-field off|f/16|f/8|f/4] [--reflections on|off] [--lamp-shadows on|off] [--scaling off|50|33] [--light-turn <degrees>]"

    /// Frames rendered for `--ray-tracing window`: enough for the denoiser's history to fill
    /// (half a second at 120 Hz).
    static let windowFrames = 60
    /// The first frames of that run, left out of the timing: the first builds every mesh's
    /// acceleration structure.
    static let untimedFrames = 4

    struct Options: Equatable {
        var output: String
        var width: Int
        var height: Int
        /// Seconds since midnight, or nil for now.
        var time: Double?
        var view: OrbitCamera
        var dial: Dial.Style
        var showsFrame: Bool
        var finishes: Finishes
        var lighting: Lighting
        var antialiasing = true
        var aperture = Aperture.off
        var effects = LightingEffects.all
        /// The share of the width and height a window run traces (`FrameRenderer`'s `liveScale`).
        var liveScale = 1.0
        /// Radians the studio is turned about the movement's axis (`RenderScene.lightTurn`).
        var lightTurn: Float = 0
    }

    /// Returns the process exit code.
    static func run(arguments: [String]) -> Int32 {
        guard let options = parse(arguments) else {
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            return 2
        }
        do {
            let renderer = try FrameRenderer()
            let scene = try MovementScene(renderer: renderer)
            let time = options.time.map { WatchTime(secondsSinceMidnight: $0) }
                ?? WatchTime(date: Date(), timeZone: .current)
            let (image, frameTimes) = try render(options, at: time, renderer: renderer, scene: scene)
            if !frameTimes.isEmpty {
                print(String(format: "GPU time per frame: %.2f ms mean, %.2f ms slowest, over %d frames",
                             frameTimes.reduce(0, +) / Double(frameTimes.count), frameTimes.max()!, frameTimes.count))
            }
            let url = URL(fileURLWithPath: options.output)
            try image.writePNG(to: url)
            print("Wrote \(options.width)x\(options.height) frame to \(url.path)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("Lepine: \(error)\n".utf8))
            return 1
        }
    }

    /// The image `--render` writes for `options` at `time`, and for a window lighting the GPU time
    /// of each timed frame in milliseconds (none for a still). Window lightings render a run of
    /// frames as the window would and time them; a ray-traced still is one long frame, so its time
    /// says nothing about the window. Also how `ReferenceImageTests` renders, so the stored images
    /// are exactly what `--render` gives.
    static func render(_ options: Options, at time: WatchTime, renderer: FrameRenderer,
                       scene: MovementScene) throws -> (image: OffscreenImage, frameTimes: [Double]) {
        func render(at time: WatchTime, history: FrameHistory? = nil) throws -> OffscreenImage {
            try frame(options, at: time, view: options.view, history: history, renderer: renderer, scene: scene)
        }
        guard options.lighting.isWindowLighting else { return (try render(at: time), []) }
        let history = FrameHistory()
        var frames: [OffscreenImage] = []
        for k in 0..<windowFrames {
            let earlier = Double(windowFrames - 1 - k) / 120
            frames.append(try render(at: WatchTime(secondsSinceMidnight: time.secondsSinceMidnight - earlier),
                                     history: history))
        }
        return (frames.last!, frames.dropFirst(untimedFrames).map { $0.gpuTime * 1000 })
    }

    /// One frame of `options` at `time` seen from `view`, through `history` for a window lighting:
    /// the one place a still and a video frame (`Movie`) are drawn, so they match. Drawn again if
    /// it fails on the GPU (`GPURetry`).
    static func frame(_ options: Options, at time: WatchTime, view: OrbitCamera, history: FrameHistory?,
                      renderer: FrameRenderer, scene: MovementScene) throws -> OffscreenImage {
        try GPURetry.draw(settle: renderer.waitUntilIdle) { try renderer.renderOffscreen(
            scene.scene(at: time, camera: view.camera(aperture: options.aperture), dial: options.dial,
                        showsFrame: options.showsFrame, finishes: options.finishes, lightTurn: options.lightTurn),
            width: options.width, height: options.height, lighting: options.lighting,
            antialiasing: options.antialiasing, history: history, liveScale: options.liveScale,
            effects: options.effects) }
    }

    static func parse(_ arguments: [String]) -> Options? {
        var output: String?
        var size = LepineApp.defaultSize
        var time: Double?
        var view = OrbitCamera.back
        var dial = Dial.defaultStyle
        var showsFrame = true
        var rayTracing = "on"
        var denoiser: LiveDenoiser?
        var occlusion: Bool?
        var samples = Lighting.stillSamplesPerPixel
        var finishes = Finishes.all
        var antialiasing = true
        var aperture = Aperture.off
        var reflections: Bool?
        var lampShadows: Bool?
        var scaling: ResolutionScaling?
        var lightTurn: Float = 0
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            switch argument {
            case "--render":
                guard let value = rest.popFirst(), !value.hasPrefix("--") else { return nil }
                output = value
            case "--size":
                guard let value = rest.popFirst() else { return nil }
                let parts = value.split(separator: "x")
                guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]),
                      (1...16_384).contains(w), (1...16_384).contains(h) else { return nil }
                size = (w, h)
            case "--time":
                guard let value = rest.popFirst(), let seconds = secondsSinceMidnight(value) else { return nil }
                time = seconds
            case "--view":
                switch rest.popFirst() {
                case "dial": view = .dial
                case "back": view = .back
                case "back-flat": view = .backFlat
                default: return nil
                }
            case "--dial":
                guard let value = rest.popFirst(), let style = Dial.Style(rawValue: value) else { return nil }
                dial = style
            case "--frame":
                switch rest.popFirst() {
                case "on": showsFrame = true
                case "off": showsFrame = false
                default: return nil
                }
            case "--ray-tracing":
                guard let value = rest.popFirst(), ["on", "off", "window"].contains(value) else { return nil }
                rayTracing = value
            case "--denoiser":
                guard let value = rest.popFirst(), let choice = LiveDenoiser(rawValue: value) else { return nil }
                denoiser = choice
            case "--ambient-occlusion":
                switch rest.popFirst() {
                case "on": occlusion = true
                case "off": occlusion = false
                default: return nil
                }
            case "--samples":
                guard let value = rest.popFirst(), value.allSatisfy({ $0.isASCII && $0.isNumber }),
                      let count = Int(value), (1...16_384).contains(count) else { return nil }
                samples = count
            case "--antialiasing":
                switch rest.popFirst() {
                case "on": antialiasing = true
                case "off": antialiasing = false
                default: return nil
                }
            case "--depth-of-field":
                guard let value = rest.popFirst(), let choice = Aperture(rawValue: value) else { return nil }
                aperture = choice
            case "--reflections", "--lamp-shadows":
                let on: Bool
                switch rest.popFirst() {
                case "on": on = true
                case "off": on = false
                default: return nil
                }
                if argument == "--reflections" { reflections = on } else { lampShadows = on }
            case "--scaling":
                // Dynamic needs a running window's frame rate.
                guard let value = rest.popFirst(), let choice = ResolutionScaling(rawValue: value),
                      choice != .dynamic else { return nil }
                scaling = choice
            case "--light-turn":
                // Degrees, as a plain number: "-30", "90", "12.5".
                guard let value = rest.popFirst(),
                      value.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-") }),
                      let degrees = Double(value), abs(degrees) <= 3600 else { return nil }
                lightTurn = Float(degrees * .pi / 180)
            case "--finishes":
                guard let value = rest.popFirst(), let choice = Finishes(argument: value) else { return nil }
                finishes = choice
            default:
                return nil
            }
        }
        // A denoiser cleans up window frames only; with a still it would silently do nothing.
        // Likewise ambient occlusion, which only the non-ray-traced picture uses.
        // And reflections of other parts, which only ray tracing has. And scaling, window frames
        // with the accumulation only.
        guard let output, denoiser == nil || rayTracing == "window", occlusion == nil || rayTracing == "off",
              rayTracing != "off" || reflections == nil,
              scaling == nil || (rayTracing == "window" && (denoiser ?? .accumulation) == .accumulation)
        else { return nil }
        let lighting: Lighting = switch rayTracing {
        case "off": occlusion == false ? .studio : .studioWithOcclusion
        case "window": .live(denoiser ?? .accumulation)
        default: .rayTraced(samplesPerPixel: samples)
        }
        return Options(output: output, width: size.width, height: size.height, time: time, view: view, dial: dial,
                       showsFrame: showsFrame, finishes: finishes, lighting: lighting, antialiasing: antialiasing,
                       aperture: aperture,
                       effects: LightingEffects(reflections: reflections ?? true, lampShadows: lampShadows ?? true),
                       liveScale: scaling?.fixedScale ?? 1, lightTurn: lightTurn)
    }

    /// "10:08:30" or "10:08:30.25" as seconds since midnight; nil unless it is a real time of day.
    static func secondsSinceMidnight(_ text: String) -> Double? {
        // Digits only (and one decimal point in the seconds): Int and Double alone would also
        // accept "+5" and "1e1".
        let isPlainNumber = { (part: Substring) in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isNumber || $0 == ".") }
                && part.filter { $0 == "." }.count <= 1 && part.first != "."
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy(isPlainNumber),
              !parts[0].contains("."), !parts[1].contains("."),
              let h = Int(parts[0]), let m = Int(parts[1]), let s = Double(parts[2]),
              (0..<24).contains(h), (0..<60).contains(m), s < 60 else { return nil }
        return Double(h * 3600 + m * 60) + s
    }
}

extension Lighting {
    /// Whether the window can draw with this lighting, so `--render` times it over a run of frames.
    var isWindowLighting: Bool {
        switch self {
        case .studio, .studioWithOcclusion, .live: true
        case .rayTraced: false
        }
    }
}

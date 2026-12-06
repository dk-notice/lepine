import Foundation
import Movement
import Renderer

/// `Lepine --render <file.png> [--size <width>x<height>] [--time HH:MM:SS] [--view dial|back|back-flat]
/// [--dial ring|full|none] [--frame on|off] [--ray-tracing on|off] [--samples <count>]`: renders one
/// frame offscreen and writes it as a PNG. The main way to check a visible change without a
/// window (docs/howto.md). Without `--time` it shows the current local time; without `--view`,
/// the back, as the window opens; without `--dial`, the ring dial (`Dial.defaultStyle`), and
/// without `--frame`, the plates and bridges, whatever the window's settings. It is ray-traced
/// unless `--ray-tracing off` (the step 7a look), at `Lighting.stillSamplesPerPixel` samples a
/// pixel unless `--samples` says otherwise.
enum RenderCommand {
    static let usage = "usage: Lepine --render <file.png> [--size <width>x<height>] [--time HH:MM:SS[.fff]] [--view dial|back|back-flat] [--dial ring|full|none] [--frame on|off] [--ray-tracing on|off] [--samples <count>]"

    struct Options: Equatable {
        var output: String
        var width: Int
        var height: Int
        /// Seconds since midnight, or nil for now.
        var time: Double?
        var view: OrbitCamera
        var dial: Dial.Style
        var showsFrame: Bool
        var lighting: Lighting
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
            let image = try renderer.renderOffscreen(
                scene.scene(at: time, camera: options.view.camera, dial: options.dial,
                            showsFrame: options.showsFrame),
                width: options.width, height: options.height, lighting: options.lighting)
            let url = URL(fileURLWithPath: options.output)
            try image.writePNG(to: url)
            print("Wrote \(options.width)x\(options.height) frame to \(url.path)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("Lepine: \(error)\n".utf8))
            return 1
        }
    }

    static func parse(_ arguments: [String]) -> Options? {
        var output: String?
        var size = LepineApp.defaultSize
        var time: Double?
        var view = OrbitCamera.back
        var dial = Dial.defaultStyle
        var showsFrame = true
        var rayTraced = true
        var samples = Lighting.stillSamplesPerPixel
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
                switch rest.popFirst() {
                case "on": rayTraced = true
                case "off": rayTraced = false
                default: return nil
                }
            case "--samples":
                guard let value = rest.popFirst(), value.allSatisfy({ $0.isASCII && $0.isNumber }),
                      let count = Int(value), (1...16_384).contains(count) else { return nil }
                samples = count
            default:
                return nil
            }
        }
        guard let output else { return nil }
        return Options(output: output, width: size.width, height: size.height, time: time, view: view, dial: dial,
                       showsFrame: showsFrame,
                       lighting: rayTraced ? .rayTraced(samplesPerPixel: samples) : .studio)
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

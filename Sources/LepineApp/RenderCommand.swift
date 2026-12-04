import Foundation
import Renderer

/// `Lepine --render <file.png> [--size <width>x<height>]`: renders one frame offscreen and writes
/// it as a PNG. The main way to check a visible change without a window (docs/howto.md).
enum RenderCommand {
    static let usage = "usage: Lepine --render <file.png> [--size <width>x<height>]"
    static let defaultSize = (width: 1280, height: 800)

    struct Options: Equatable {
        var output: String
        var width: Int
        var height: Int
    }

    /// Returns the process exit code.
    static func run(arguments: [String]) -> Int32 {
        guard let options = parse(arguments) else {
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            return 2
        }
        do {
            let image = try FrameRenderer().renderOffscreen(width: options.width, height: options.height)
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
        var size = defaultSize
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
            default:
                return nil
            }
        }
        guard let output else { return nil }
        return Options(output: output, width: size.width, height: size.height)
    }
}

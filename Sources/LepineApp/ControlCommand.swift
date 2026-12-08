import Foundation
import Movement
import Renderer

/// One line sent over the control channel (step 10), read into what it asks. Plain values only,
/// so reading can be tested without a window; `RemoteControl` carries the command out.
///
/// The lines, one reply line each (`help` lists them):
///
///     get [option]                 the option's value, or every option as name=value
///     set <option> <value>         as choosing it in its menu (and kept, as the menu keeps it)
///     stats                        frames per second, GPU time a frame, the drawable's size
///     frames <seconds>             records 1 to 60 s of frames and reports how well they kept up
///     camera [yaw <rad>] [pitch <rad>] [distance <mm>] [target <x> <y> <z>]   read, or set some
///     reset-view                   View → Reset View
///     screenshot <absolute path>   the window's next frame, exactly as drawn, as a PNG
///     record <n> <absolute folder> the window's next n frames (1 to 120), as frame-000.png …
///     still <samples> <absolute path>  the window's view rendered clean, as a PNG
///     time                         the time the hands show, HH:MM:SS.mmm
///     video [seconds <s>] [fps <n>] [size <w>x<h>] [speed <speed>] [orbit <turns>]
///           [quality ray-traced|window] [codec h264|hevc|prores] <absolute path>
///                                  File → Export Video…'s movie, from the window as it is; replies
///                                  at once while it writes (step 17b)
///     video status                 how far the latest movie has got, or how it ended
///     video cancel                 stops the movie being written; nothing is kept
///     help
enum ControlCommand: Equatable {
    case help
    /// Nil: every option.
    case get(ControlOption?)
    /// The value is already checked against the option's choices.
    case set(ControlOption, String)
    case stats
    /// Seconds to record, 1 to 60.
    case frames(seconds: Int)
    /// Nil: read the camera.
    case camera(CameraChange?)
    case resetView
    case screenshot(path: String)
    /// Frames to record, 1 to 120, and the folder they go in.
    case record(count: Int, folder: String)
    /// Paths a pixel, 1 to 4096, and the PNG's path.
    case still(samples: Int, path: String)
    case time
    /// The sheet's choices (speed nil: the window's) and the movie's path.
    case video(VideoExportChoices, path: String)
    case videoStatus
    case videoCancel

    /// The camera values a `camera` line sets; the others stay as they are.
    struct CameraChange: Equatable {
        var yaw: Double?
        var pitch: Double?
        var distance: Double?
        var target: SIMD3<Double>?
    }

    /// Reads one line (words separated by spaces). Throws a message to send back for anything
    /// it doesn't understand.
    static func parse(_ line: String) throws(ControlError) -> ControlCommand {
        let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let name = words.first else { throw ControlError("empty command") }
        let arguments = Array(words.dropFirst())
        switch name {
        case "help":
            try expect(arguments, count: 0, usage: "help")
            return .help
        case "get":
            guard arguments.count <= 1 else { throw ControlError("usage: get [option]") }
            return .get(try arguments.first.map(option(named:)))
        case "set":
            guard arguments.count == 2 else { throw ControlError("usage: set <option> <value>") }
            let option = try option(named: arguments[0])
            guard option.accepts(arguments[1]) else {
                throw ControlError("\(option.rawValue) takes \(option.choices), not \(arguments[1])")
            }
            return .set(option, arguments[1])
        case "stats":
            try expect(arguments, count: 0, usage: "stats")
            return .stats
        case "frames":
            guard arguments.count == 1, let seconds = Int(arguments[0]), framesRange.contains(seconds) else {
                throw ControlError("usage: frames <seconds, \(framesRange.lowerBound) to \(framesRange.upperBound)>")
            }
            return .frames(seconds: seconds)
        case "camera":
            return .camera(arguments.isEmpty ? nil : try cameraChange(arguments))
        case "reset-view":
            try expect(arguments, count: 0, usage: "reset-view")
            return .resetView
        case "screenshot":
            let path = rest(of: line, after: 1)
            guard path.hasPrefix("/") else { throw ControlError("usage: screenshot <absolute path to a .png>") }
            return .screenshot(path: path)
        case "record":
            let usage = ControlError("usage: record <frames, \(recordRange.lowerBound) to \(recordRange.upperBound)> <absolute folder>")
            let folder = rest(of: line, after: 2)
            guard arguments.count >= 2, let count = Int(arguments[0]), recordRange.contains(count),
                  folder.hasPrefix("/") else { throw usage }
            return .record(count: count, folder: folder)
        case "still":
            let usage = ControlError("usage: still <samples, \(stillRange.lowerBound) to \(stillRange.upperBound)> <absolute path to a .png>")
            let path = rest(of: line, after: 2)
            guard arguments.count >= 2, let samples = Int(arguments[0]), stillRange.contains(samples),
                  path.hasPrefix("/") else { throw usage }
            return .still(samples: samples, path: path)
        case "time":
            try expect(arguments, count: 0, usage: "time")
            return .time
        case "video":
            if arguments == ["status"] { return .videoStatus }
            if arguments == ["cancel"] { return .videoCancel }
            return try video(line, arguments)
        default:
            throw ControlError("unknown command \(name); try help")
        }
    }

    /// How long `frames` may record, in whole seconds.
    static let framesRange = 1...60
    /// How many frames `record` takes: each full-screen frame waiting to be written holds about
    /// 40 MB.
    static let recordRange = 1...120
    /// Paths a pixel `still` takes.
    static let stillRange = 1...4096
    /// How long the channel waits for a `still`: 256 paths a pixel full screen take seconds.
    static let stillTimeout: TimeInterval = 120

    /// The line after its first `words` words, so a path may hold spaces.
    private static func rest(of line: String, after words: Int) -> String {
        var rest = Substring(line)
        for _ in 0..<words {
            rest = rest.drop(while: \.isWhitespace).drop(while: { !$0.isWhitespace })
        }
        return rest.trimmingCharacters(in: .whitespaces)
    }

    /// How long the channel waits for the reply to `line`: its usual limit, plus the recording
    /// time for `frames`.
    static func replyTimeout(for line: String) -> TimeInterval {
        switch try? parse(line) {
        case .frames(let seconds)?: return ControlChannel.replyTimeout + Double(seconds)
        // At 30 fps and with each PNG written off the main thread: a quarter second a frame.
        case .record(let count, _)?: return ControlChannel.replyTimeout + Double(count) / 4
        case .still?: return stillTimeout
        default: return ControlChannel.replyTimeout
        }
    }

    /// The reply to `help`: one line.
    static let helpText = "commands: get [option]; set <option> <value>; stats; frames <seconds>; "
        + "camera [yaw <radians>] [pitch <radians>] [distance <mm>] [target <x> <y> <z>]; reset-view; "
        + "screenshot <absolute path.png>; record <frames> <absolute folder>; still <samples> <absolute path.png>; "
        + "time; video [seconds <s>] [fps <n>] [size <w>x<h>] [speed <speed>] [orbit <turns>] "
        + "[quality ray-traced|window] [codec h264|hevc|prores] <absolute path>; video status; video cancel; help. options: "
        + ControlOption.allCases.map { "\($0.rawValue) \($0.choices)" }.joined(separator: ", ")

    private static func expect(_ arguments: [String], count: Int, usage: String) throws(ControlError) {
        guard arguments.count == count else { throw ControlError("usage: \(usage)") }
    }

    private static func option(named name: String) throws(ControlError) -> ControlOption {
        guard let option = ControlOption(rawValue: name) else {
            throw ControlError("unknown option \(name); options: "
                + ControlOption.allCases.map(\.rawValue).joined(separator: ", "))
        }
        return option
    }

    static let videoUsage = "usage: video [seconds <s>] [fps <n>] [size <w>x<h>] [speed <speed>] [orbit <turns>] "
        + "[quality ray-traced|window] [codec h264|hevc|prores] <absolute path.mp4|.mov>; video status; video cancel"

    /// `video`'s choices, each a name and a value, then the path (which may hold spaces). What a
    /// movie can't be made of (too long, an odd size) is checked when it starts, as the sheet's are.
    private static func video(_ line: String, _ arguments: [String]) throws(ControlError) -> ControlCommand {
        let usage = ControlError(videoUsage)
        var choices = VideoExportChoices()
        var words = arguments[...]
        var consumed = 0
        func value() throws(ControlError) -> String {
            guard let word = words.popFirst(), !word.hasPrefix("/") else { throw usage }
            consumed += 1
            return word
        }
        func number() throws(ControlError) -> Double {
            // Finite numbers only: Double also reads "nan" and "inf".
            guard let number = Double(try value()), number.isFinite else { throw usage }
            return number
        }
        var named: Set<String> = []
        while let word = words.first, !word.hasPrefix("/") {
            words.removeFirst()
            consumed += 1
            // Each choice once, as `camera` takes each value once.
            guard named.insert(word).inserted else { throw usage }
            switch word {
            case "seconds": choices.seconds = try number()
            case "fps":
                guard let rate = Int(try value()) else { throw usage }
                choices.framesPerSecond = rate
            case "size":
                let parts = try value().split(separator: "x")
                guard parts.count == 2, let width = Int(parts[0]), let height = Int(parts[1]),
                      (2...16_384).contains(width), (2...16_384).contains(height) else { throw usage }
                (choices.width, choices.height) = (width, height)
            case "speed":
                guard let speed = WatchClock.Speed(name: try value()) else { throw usage }
                choices.speed = speed
            case "orbit": choices.orbit = try number()
            case "quality":
                guard let quality = VideoExportChoices.Quality(rawValue: try value()) else { throw usage }
                choices.quality = quality
            case "codec":
                guard let codec = Movie.Codec(rawValue: try value()) else { throw usage }
                choices.codec = codec
            default: throw usage
            }
        }
        let path = rest(of: line, after: 1 + consumed)
        guard path.hasPrefix("/") else { throw usage }
        return .video(choices, path: path)
    }

    private static func cameraChange(_ arguments: [String]) throws(ControlError) -> CameraChange {
        let usage = ControlError("usage: camera [yaw <radians>] [pitch <radians>] [distance <mm>] [target <x> <y> <z>]")
        var change = CameraChange()
        var rest = arguments[...]
        func number() throws(ControlError) -> Double {
            // Finite numbers only: Double also reads "nan" and "inf".
            guard let word = rest.popFirst(), let value = Double(word), value.isFinite else { throw usage }
            return value
        }
        while let word = rest.popFirst() {
            switch word {
            case "yaw" where change.yaw == nil: change.yaw = try number()
            case "pitch" where change.pitch == nil: change.pitch = try number()
            case "distance" where change.distance == nil: change.distance = try number()
            case "target" where change.target == nil: change.target = [try number(), try number(), try number()]
            default: throw usage
            }
        }
        return change
    }
}

/// The options `get` and `set` take: every menu choice, by the names `--render` uses where
/// it has them.
enum ControlOption: String, CaseIterable {
    case dial
    case frame
    case finishes
    case rayTracing = "ray-tracing"
    /// Lighting → Ray Tracing: Shadows and Reflections (on) or Shadows (off) (step 13a).
    case reflections
    /// Lighting → Lamp Shadows: aimed shadow rays with ray tracing (step 13a), shadow maps without
    /// (step 13b-1).
    case lampShadows = "lamp-shadows"
    /// Lighting → Moving Light: the studio turning about the movement's axis (step 15).
    case movingLight = "moving-light"
    case denoiser
    case ambientOcclusion = "ambient-occlusion"
    case antialiasing
    case depthOfField = "depth-of-field"
    case speed
    case frameRate = "frame-rate"
    case statistics
    case fullscreen
    /// Performance → Ray Tracing Paths (step 12b): fill the GPU, or one path a pixel.
    case paths
    /// Performance → Resolution Scaling (step 14a): off, dynamic, 50 or 33.
    case scaling
    /// Paths a pixel each ray-traced window frame traces: `get` gives the count traced now; `set`
    /// fixes it for measuring, in place of `paths`, until `set samples auto` (step 11b; not kept).
    case samples

    /// The values it takes, as `help` and error messages show them.
    var choices: String {
        switch self {
        case .dial: Dial.Style.allCases.map(\.rawValue).joined(separator: "|")
        case .denoiser: LiveDenoiser.allCases.map(\.rawValue).joined(separator: "|")
        case .depthOfField: Aperture.allCases.map(\.rawValue).joined(separator: "|")
        case .finishes: "all|none|" + Finishes.names.map(\.name).joined(separator: ",")
        case .speed: WatchClock.Speed.allCases.map(\.name).joined(separator: "|")
        case .frameRate: FrameRate.allCases.map { String($0.rawValue) }.joined(separator: "|")
        case .paths: RayTracingPaths.allCases.map(\.rawValue).joined(separator: "|")
        case .scaling: ResolutionScaling.allCases.map(\.rawValue).joined(separator: "|")
        case .samples: "auto|" + Self.sampleChoices.map(String.init).joined(separator: "|")
        case .frame, .rayTracing, .reflections, .lampShadows, .movingLight, .ambientOcclusion, .antialiasing, .statistics,
             .fullscreen: "on|off"
        }
    }

    func accepts(_ value: String) -> Bool {
        switch self {
        case .dial: Dial.Style(rawValue: value) != nil
        case .denoiser: LiveDenoiser(rawValue: value) != nil
        case .depthOfField: Aperture(rawValue: value) != nil
        case .finishes: Finishes(argument: value) != nil
        case .speed: WatchClock.Speed(name: value) != nil
        case .frameRate: Int(value).flatMap(FrameRate.init(rawValue:)) != nil
        case .paths: RayTracingPaths(rawValue: value) != nil
        case .scaling: ResolutionScaling(rawValue: value) != nil
        case .samples: value == "auto" || Self.sampleChoices.map(String.init).contains(value)
        case .frame, .rayTracing, .reflections, .lampShadows, .movingLight, .ambientOcclusion, .antialiasing, .statistics,
             .fullscreen: value == "on" || value == "off"
        }
    }
}

extension ControlOption {
    /// What `samples` takes: doublings up to one batch of paths (`RayTracedLighting.samplesPerBatch`).
    static let sampleChoices = [1, 2, 4, 8, 16]
}

/// The Time menu's choices by the names the control channel uses.
extension WatchClock.Speed {
    var name: String {
        switch self {
        case .stopped: "stopped"
        case .thousandth: "1/1000"
        case .hundredth: "1/100"
        case .tenth: "1/10"
        case .realTime: "real-time"
        case .times10: "x10"
        case .times60: "x60"
        case .times3600: "x3600"
        }
    }

    init?(name: String) {
        guard let match = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = match
    }
}

/// A message sent back instead of a result, as "error: <message>".
struct ControlError: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

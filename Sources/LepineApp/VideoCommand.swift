import Foundation
import Movement
import Renderer

/// `Lepine --video <file.mp4|file.mov> [--duration <seconds>] [--fps <rate>] [--codec h264|hevc|prores]
/// [--orbit <turns>] [--speed <speed>]`, plus any of `--render`'s other options: writes a movie
/// (`Movie`) without a window (step 17a). Every frame is drawn as `--render` would draw a still
/// with the same options (ray-traced at 256 samples unless `--ray-tracing` or `--samples` say
/// otherwise), at 1920x1080 unless `--size` says otherwise, starting at `--time` or now.
/// `--speed` takes the Time menu's speeds as numbers: `0` (paused), `1/1000`, `1/100`, `1/10`,
/// `1` (the default), `10`, `60` or `3600`.
enum VideoCommand {
    static let usage = "usage: Lepine --video <file.mp4|file.mov> [--duration <seconds>] [--fps <1-120>] [--codec h264|hevc|prores] [--orbit <turns>] [--speed 0|1/1000|1/100|1/10|1|10|60|3600] [any --render option but --render]"

    /// Runs the command and exits: the process's exit code is 0 on success, 2 for a bad command
    /// line, 1 if the movie couldn't be made. Rendering and encoding run on the main actor, which
    /// `dispatchMain` serves until the work exits.
    static func run(arguments: [String]) -> Never {
        let movie: Movie
        switch parse(arguments, now: WatchTime(date: Date(), timeZone: .current)) {
        case .success(let parsed): movie = parsed
        case .failure(let problem):
            if let reason = problem.reason { FileHandle.standardError.write(Data("Lepine: \(reason)\n".utf8)) }
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            exit(2)
        }
        Task { @MainActor in
            exit(await write(movie))
        }
        dispatchMain()
    }

    @MainActor
    private static func write(_ movie: Movie) async -> Int32 {
        let started = Date()
        let showsProgress = isatty(FileHandle.standardError.fileDescriptor) != 0
        do {
            let renderer = try FrameRenderer()
            let scene = try MovementScene(renderer: renderer)
            try await movie.write(renderer: renderer, scene: scene) { done in
                if showsProgress {
                    FileHandle.standardError.write(Data("\rFrame \(done) of \(movie.frameCount)".utf8))
                }
            }
            if showsProgress { FileHandle.standardError.write(Data("\n".utf8)) }
            let seconds = Date().timeIntervalSince(started)
            print("Wrote \(movie.summary) to \(URL(fileURLWithPath: movie.picture.output).path) in "
                  + String(format: "%.1f s", seconds))
            return 0
        } catch {
            if showsProgress { FileHandle.standardError.write(Data("\n".utf8)) }
            FileHandle.standardError.write(Data("Lepine: \(error)\n".utf8))
            return 1
        }
    }

    /// Why a command line was refused: a reason worth printing above the usage, or nil when the
    /// usage alone says it.
    struct Refusal: Error, Equatable {
        var reason: String?
    }

    /// The movie a command line asks for, its start `now` unless `--time` is given. The video's
    /// own options are taken out and the rest handed to `RenderCommand.parse`, so a frame accepts
    /// exactly what a still does.
    static func parse(_ arguments: [String], now: WatchTime) -> Result<Movie, Refusal> {
        var output: String?
        var duration = Movie.defaultDuration
        var framesPerSecond = 30
        var codec: Movie.Codec?
        var orbit = 0.0
        var speed = WatchClock.Speed.realTime
        var picture: [String] = []
        var rest = arguments[...]
        let refused = Result<Movie, Refusal>.failure(Refusal())
        while let argument = rest.popFirst() {
            switch argument {
            case "--video":
                guard output == nil, let value = rest.popFirst(), !value.hasPrefix("--") else { return refused }
                output = value
            case "--duration":
                guard let value = rest.popFirst(), let seconds = plainNumber(value), seconds > 0 else { return refused }
                duration = seconds
            case "--fps":
                guard let value = rest.popFirst(), value.allSatisfy({ $0.isASCII && $0.isNumber }),
                      let rate = Int(value), Movie.framesPerSecondRange.contains(rate) else { return refused }
                framesPerSecond = rate
            case "--codec":
                guard let value = rest.popFirst(), let choice = Movie.Codec(rawValue: value) else { return refused }
                codec = choice
            case "--orbit":
                guard let value = rest.popFirst(), let turns = plainNumber(value, signed: true), abs(turns) <= 100
                else { return refused }
                orbit = turns
            case "--speed":
                guard let value = rest.popFirst(), let choice = speeds[value] else { return refused }
                speed = choice
            case "--render":
                // A still's output: the movie is the output here.
                return refused
            default:
                picture.append(argument)
            }
        }
        guard let output,
              var still = RenderCommand.parse(["--render", output] + picture) else { return refused }
        if !picture.contains("--size") { (still.width, still.height) = Movie.defaultSize }
        let start = still.time.map { WatchTime(secondsSinceMidnight: $0) } ?? now
        let movie = Movie(picture: still, start: start, duration: duration, framesPerSecond: framesPerSecond,
                          codec: codec ?? .h264, orbit: orbit, speed: speed)
        if let problem = movie.problem { return .failure(Refusal(reason: problem)) }
        return .success(movie)
    }

    /// The Time menu's speeds, as `--speed` writes them.
    static let speeds: [String: WatchClock.Speed] = [
        "0": .stopped, "1/1000": .thousandth, "1/100": .hundredth, "1/10": .tenth, "1": .realTime,
        "10": .times10, "60": .times60, "3600": .times3600,
    ]

    /// "10", "2.5" (and "-1" when `signed`) as a number: digits and one decimal point only, since
    /// Double alone would also take "1e1", "inf" and "nan".
    private static func plainNumber(_ text: String, signed: Bool = false) -> Double? {
        var digits = Substring(text)
        if signed, digits.first == "-" { digits = digits.dropFirst() }
        guard !digits.isEmpty, digits.first != ".", digits.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              digits.filter({ $0 == "." }).count <= 1 else { return nil }
        return Double(text)
    }
}

import Foundation
import Movement
import Renderer

/// A movie of the movement: what `--video` makes (step 17a). Each frame is a `--render` picture
/// (`picture`, whose output path is the movie file), posed for its own moment and camera.
///
/// Frame `n` shows `start` plus `n ÷ framesPerSecond` seconds of movie times `speed` of watch time,
/// worked out from the frame number, never added up frame by frame, so the hands keep exact time
/// over any length (`CLAUDE.md`, "Architecture"). With `orbit`, the camera turns that many times
/// about the vertical over the movie, frame `n` at `n ÷ frames` of the way, so a whole number of
/// turns loops without a repeated frame. (The frame arithmetic is Antikythera's `Movie`, MIT, same
/// owner.)
struct Movie: Equatable {
    enum Codec: String, CaseIterable {
        /// 8-bit H.264: plays anywhere.
        case h264
        /// 8-bit HEVC: about half H.264's size for the same look. 8-bit because the frames are
        /// (owner agreed, 2026-12-08).
        case hevc
        /// ProRes 422: for editing, in a `.mov`.
        case prores

        var label: String {
            switch self {
            case .h264: "H.264"
            case .hevc: "HEVC"
            case .prores: "ProRes 422"
            }
        }

        /// The file extensions each codec may be written to.
        var allowedExtensions: [String] { self == .prores ? ["mov"] : ["mp4", "mov"] }
    }

    /// Everything a single frame needs, as `--render` takes it; `picture.output` is the movie.
    var picture: RenderCommand.Options
    /// The watch time of frame 0.
    var start: WatchTime
    /// Seconds of movie.
    var duration: Double
    var framesPerSecond = 30
    var codec = Codec.h264
    /// Turns of the camera about the vertical over the movie; 0 keeps it still.
    var orbit = 0.0
    /// Watch seconds per movie second: the Time menu's speeds.
    var speed = WatchClock.Speed.realTime

    static let defaultDuration = 10.0
    static let defaultSize = (width: 1920, height: 1080)
    static let framesPerSecondRange = 1...120
    /// An hour at 30 frames a second: far beyond any use, short of filling a disk by a typo.
    static let maximumFrames = 108_000
    /// Window frames a second the window lighting is drawn at between movie frames, as the
    /// window draws them at Performance → Frame Rate's default.
    static let windowRate = 120

    /// Whole frames: the duration times the frame rate, rounded to the nearest. Held below
    /// Int's range, so an absurd duration is refused by `problem` rather than trapping.
    var frameCount: Int { Int(min(duration * Double(framesPerSecond), Double(Int32.max)).rounded()) }

    /// The watch time at `frame` (fractional between frames, for the window lighting's in-between
    /// frames): `start` plus that many frames' worth of movie time at `speed`.
    func time(atFrame frame: Double) -> WatchTime {
        WatchTime(secondsSinceMidnight: start.secondsSinceMidnight + frame / Double(framesPerSecond) * speed.rawValue)
    }

    /// The camera at `frame`: `picture.view`, turned `orbit` times about the vertical over the movie.
    func camera(atFrame frame: Double) -> OrbitCamera {
        var camera = picture.view
        camera.yaw += 2 * .pi * orbit * frame / Double(frameCount)
        return camera
    }

    /// Window frames drawn for each movie frame with a window lighting, the last one kept: the
    /// window's 120 a second, so the accumulation and antialiasing settle as they do on screen.
    var windowFramesPerFrame: Int { max(1, Int((Double(Self.windowRate) / Double(framesPerSecond)).rounded())) }

    /// Why this movie can't be made, or nil.
    var problem: String? {
        if !Self.framesPerSecondRange.contains(framesPerSecond) { return "frames a second must be 1 to 120" }
        if frameCount < 1 { return "the movie is shorter than one frame: make it longer" }
        if frameCount > Self.maximumFrames {
            return "the movie would have \(frameCount) frames; at most \(Self.maximumFrames)"
        }
        // H.264 and HEVC store color at half resolution, two pixels by two.
        if codec != .prores && (picture.width % 2 != 0 || picture.height % 2 != 0) {
            return "\(codec.label) needs an even width and height"
        }
        let ext = URL(fileURLWithPath: picture.output).pathExtension.lowercased()
        if !codec.allowedExtensions.contains(ext) {
            return "\(codec.label) is written to a \(codec.allowedExtensions.map { "." + $0 }.joined(separator: " or ")) file"
        }
        return nil
    }

    /// One line for the command's report: "300 frames (10 s at 30 a second), 1920x1080 H.264".
    var summary: String {
        "\(frameCount) frames (\(duration.formatted()) s at \(framesPerSecond) a second), "
            + "\(picture.width)x\(picture.height) \(codec.label)"
    }
}

extension Movie {
    /// Draws every frame and writes the movie, reporting each frame done to `progress`.
    /// Cancelling the task stops it, and on any failure what was written is removed: a movie
    /// file is either whole or absent, and one already there is replaced only by a whole one.
    @MainActor
    func write(renderer: FrameRenderer, scene: MovementScene, progress: (Int) -> Void = { _ in }) async throws {
        if let problem { throw MovieWriter.Failure(problem) }
        let output = try MovieWriter(self)
        do {
            // A window lighting carries one history through the movie, warmed up first over the
            // same run `--render` draws before its frame, so frame 0 is as settled as a still.
            let history = picture.lighting.isWindowLighting ? FrameHistory() : nil
            if let history {
                let step = 1 / Double(windowFramesPerFrame)
                for k in stride(from: RenderCommand.windowFrames - 1, to: 0, by: -1) {
                    try Task.checkCancellation()
                    let frame = -Double(k) * step
                    _ = try draw(atFrame: frame, history: history, renderer: renderer, scene: scene)
                }
            }
            for index in 0..<frameCount {
                try Task.checkCancellation()
                var image: OffscreenImage?
                // With a window lighting, the window frames between the last movie frame and this one.
                let steps = history == nil || index == 0 ? 1 : windowFramesPerFrame
                for k in stride(from: steps - 1, through: 0, by: -1) {
                    image = try draw(atFrame: Double(index) - Double(k) / Double(steps), history: history,
                                     renderer: renderer, scene: scene)
                }
                try await output.append(image!, index: index)
                progress(index + 1)
                await Task.yield()
            }
            try await output.finish()
        } catch {
            output.discard()
            throw error
        }
    }

    private func draw(atFrame frame: Double, history: FrameHistory?, renderer: FrameRenderer,
                      scene: MovementScene) throws -> OffscreenImage {
        try RenderCommand.frame(picture, at: time(atFrame: frame), view: camera(atFrame: frame), history: history,
                                renderer: renderer, scene: scene)
    }
}

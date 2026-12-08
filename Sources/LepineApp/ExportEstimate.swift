import Foundation
import Movement
import Renderer

/// How long a movie will take on this Mac and how big its file will be, for File → Export
/// Video…'s estimate line (step 17b).
///
/// The time comes from trial frames rendered with the movie's own settings at a quarter and half
/// its width and height, timed by the wall clock: a frame's time is taken as a fixed part plus a
/// part per pixel, fitted to the two, so a slower or faster Mac gets its own estimate. The size
/// comes from bytes a pixel each codec gave on Lepine's movies (`bytesPerPixel`).
struct ExportEstimate: Equatable {
    /// Seconds each drawn frame takes whatever its size.
    var fixedSeconds: Double
    /// Seconds each drawn frame takes per pixel.
    var secondsPerPixel: Double

    /// The straight line through two timed frames, never sloping down or below zero (timings
    /// jitter, and a negative cost would estimate nonsense).
    init(small: (pixels: Int, seconds: Double), large: (pixels: Int, seconds: Double)) {
        let slope = large.pixels > small.pixels
            ? (large.seconds - small.seconds) / Double(large.pixels - small.pixels) : 0
        secondsPerPixel = max(0, slope)
        fixedSeconds = max(0, large.seconds - secondsPerPixel * Double(large.pixels))
    }

    /// Frames drawn to make `movie`: one a movie frame for stills; with a window lighting, the
    /// warm-up run and the window frames between movie frames as well (`Movie.write`).
    static func framesDrawn(for movie: Movie) -> Int {
        guard movie.picture.lighting.isWindowLighting else { return movie.frameCount }
        return RenderCommand.windowFrames + (movie.frameCount - 1) * movie.windowFramesPerFrame
    }

    /// Seconds `movie` should take to make.
    func seconds(for movie: Movie) -> Double {
        let perFrame = fixedSeconds + secondsPerPixel * Double(movie.picture.width * movie.picture.height)
        return perFrame * Double(Self.framesDrawn(for: movie))
    }

    /// Bytes a pixel of one frame, measured on 2-second 1920 × 1080 ray-traced movies of the
    /// movement at 10:08:30 (step 17b, video-export.md): with a still camera only the train and
    /// balance change between frames; turning, every pixel does, so H.264 and HEVC grow five to
    /// seven times. ProRes changes little either way.
    static func bytesPerPixel(_ codec: Movie.Codec, turning: Bool) -> Double {
        switch (codec, turning) {
        case (.h264, false): 0.0090
        case (.h264, true): 0.048
        case (.hevc, false): 0.0044
        case (.hevc, true): 0.029
        case (.prores, false): 0.23
        case (.prores, true): 0.19
        }
    }

    /// Bytes `movie`'s file should hold, roughly.
    static func bytes(for movie: Movie) -> Double {
        bytesPerPixel(movie.codec, turning: movie.orbit != 0)
            * Double(movie.picture.width * movie.picture.height * movie.frameCount)
    }

    /// Times trial frames of `movie`'s picture at a quarter and half its width and height (after
    /// a tiny untimed one, which builds what the first frame builds). Blocks the main thread for
    /// those frames: about a tenth of a second for a full HD ray-traced movie on an M4 Max (worked
    /// out from its 0.3 s frame, not measured).
    @MainActor
    static func measure(_ movie: Movie, renderer: FrameRenderer, scene: MovementScene) throws -> ExportEstimate {
        // Drawn between the window's frames: let those already on the GPU finish first.
        renderer.waitUntilIdle()
        var picture = movie.picture
        let time = movie.start
        func timed(width: Int, height: Int, frames: Int, untimed: Int) throws -> Double {
            (picture.width, picture.height) = (max(2, width), max(2, height))
            let history = picture.lighting.isWindowLighting ? FrameHistory() : nil
            var started = Date()
            for index in 0..<(untimed + frames) {
                if index == untimed { started = Date() }
                _ = try RenderCommand.frame(picture, at: time, view: movie.camera(atFrame: 0), history: history,
                                            renderer: renderer, scene: scene)
            }
            return Date().timeIntervalSince(started) / Double(frames)
        }
        // A window lighting's frames are quick and its history's first frames unlike the rest,
        // so it times a few after a few.
        let (frames, untimed) = picture.lighting.isWindowLighting ? (4, 4) : (1, 0)
        _ = try timed(width: 64, height: 36, frames: 1, untimed: 0)
        let (width, height) = (movie.picture.width, movie.picture.height)
        let small = try timed(width: width / 4, height: height / 4, frames: frames, untimed: untimed)
        let large = try timed(width: width / 2, height: height / 2, frames: frames, untimed: untimed)
        return ExportEstimate(small: ((width / 4) * (height / 4), small), large: ((width / 2) * (height / 2), large))
    }

    /// "about 1 min 32 s", "about 40 s", "about 2 h 5 min".
    static func durationText(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        if whole < 60 { return "about \(max(1, whole)) s" }
        if whole < 3600 { return "about \(whole / 60) min \(whole % 60) s" }
        return "about \(whole / 3600) h \(whole / 60 % 60) min"
    }

    /// "about 21 MB".
    static func sizeText(_ bytes: Double) -> String {
        "about " + ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

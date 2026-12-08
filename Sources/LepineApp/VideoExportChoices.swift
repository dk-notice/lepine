import Foundation
import Movement
import Renderer

/// What File → Export Video… (and the control channel's `video`) asks for, on top of what the
/// window shows (step 17b): the movie's length, frame rate, size, speed, camera turns, quality and
/// format. Turned into a `Movie` with the window's moment, camera and menu settings, so the sheet
/// writes exactly what `--video` would write with the same options.
struct VideoExportChoices: Equatable {
    /// Ray-traced stills (`--video`'s default) or the window's own lighting (`--ray-tracing window`
    /// or `off`, as the window draws).
    enum Quality: String, CaseIterable {
        case rayTraced = "ray-traced"
        case window

        var label: String {
            switch self {
            case .rayTraced: "Ray-traced (best)"
            case .window: "As in the window (faster)"
            }
        }
    }

    /// The sizes the sheet offers: video's usual three, all even, as H.264 and HEVC need.
    static let sizes = [(width: 1280, height: 720), (width: 1920, height: 1080), (width: 3840, height: 2160)]
    static let frameRates = [24, 30, 60]

    var seconds = Movie.defaultDuration
    var framesPerSecond = 30
    var width = Movie.defaultSize.width
    var height = Movie.defaultSize.height
    /// Nil: the window's speed.
    var speed: WatchClock.Speed?
    var orbit = 0.0
    var quality = Quality.rayTraced
    var codec = Movie.Codec.h264

    /// What the window shows, as a movie's first frame takes it.
    struct WindowPicture {
        /// The window's camera and menu settings, with its own lighting; output and size unset.
        var picture: RenderCommand.Options
        /// The time on the window's hands.
        var start: WatchTime
        var speed: WatchClock.Speed
    }

    /// The movie these choices make from `window`, written to `output`.
    func movie(from window: WindowPicture, output: String) -> Movie {
        var picture = window.picture
        picture.output = output
        (picture.width, picture.height) = (width, height)
        if quality == .rayTraced { picture.lighting = .rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel) }
        // Performance → Resolution Scaling is for keeping the window's frame rate: a movie
        // traces every pixel.
        picture.liveScale = 1
        picture.time = window.start.secondsSinceMidnight
        return Movie(picture: picture, start: window.start, duration: seconds, framesPerSecond: framesPerSecond,
                     codec: codec, orbit: orbit, speed: speed ?? window.speed)
    }

    /// Why these choices can't make a movie, or nil. The movie's own checks (frames, sizes) are
    /// `Movie.problem`'s; these catch what a typed field can hold that `--video` would refuse.
    var problem: String? {
        if !(seconds.isFinite && seconds > 0) { return "the length must be more than 0 seconds" }
        if !(orbit.isFinite && abs(orbit) <= 100) { return "turns round must be at most 100 either way" }
        return nil
    }

    /// The extension the save panel gives the file: `.mov` for ProRes, `.mp4` otherwise.
    var fileExtension: String { codec == .prores ? "mov" : "mp4" }
}

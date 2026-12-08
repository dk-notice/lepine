import Foundation
import Testing
@testable import LepineApp
import Movement
import Renderer

/// File → Export Video…'s choices turned into a movie from the window (step 17b), and the
/// estimate's arithmetic.
@Suite struct VideoExportChoicesTests {
    /// A window at 10:08:30 seen from the dial, ray-traced live, depth of field on, the studio
    /// turned and the clock at 1/10 speed.
    static let window: VideoExportChoices.WindowPicture = {
        var picture = RenderCommand.parse(["--render", "unused.png", "--time", "10:08:30", "--view", "dial",
                                           "--ray-tracing", "window", "--depth-of-field", "f/8",
                                           "--light-turn", "30", "--scaling", "50"])!
        picture.output = ""
        return .init(picture: picture, start: WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30), speed: .tenth)
    }()

    /// Untouched, the choices make ten seconds of full HD H.264 at 30 a second, ray-traced, from
    /// the window's time, camera, settings and speed, tracing every pixel.
    @Test func plainChoicesStartFromTheWindow() {
        let movie = VideoExportChoices().movie(from: Self.window, output: "/a.mp4")
        #expect(movie.frameCount == 300)
        #expect((movie.picture.width, movie.picture.height) == (1920, 1080))
        #expect(movie.codec == .h264)
        #expect(movie.picture.lighting == .rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel))
        #expect(movie.start == Self.window.start)
        #expect(movie.speed == .tenth)
        #expect(movie.picture.view == .dial)
        #expect(movie.picture.aperture == .f8)
        #expect(movie.picture.lightTurn == Self.window.picture.lightTurn)
        #expect(movie.picture.liveScale == 1)
        #expect(movie.picture.output == "/a.mp4")
    }

    /// "As in the window" keeps the window's lighting; a chosen speed replaces the window's.
    @Test func windowQualityAndAChosenSpeed() {
        var choices = VideoExportChoices()
        choices.quality = .window
        choices.speed = .times60
        let movie = choices.movie(from: Self.window, output: "/a.mp4")
        #expect(movie.picture.lighting == .live(.accumulation))
        #expect(movie.speed == .times60)
    }

    /// The sheet makes exactly the movie `--video` makes with the same options.
    @Test func theSheetMakesWhatTheCommandLineMakes() throws {
        var window = Self.window
        window.picture = RenderCommand.parse(["--render", "", "--time", "10:08:30", "--view", "dial",
                                              "--light-turn", "30"])!
        let choices = VideoExportChoices(seconds: 4, framesPerSecond: 60, width: 1280, height: 720, speed: .tenth,
                                         orbit: 1, quality: .rayTraced, codec: .hevc)
        let fromSheet = choices.movie(from: window, output: "/a.mp4")
        let fromCommandLine = try VideoCommand.parse(
            ["--video", "/a.mp4", "--time", "10:08:30", "--view", "dial", "--light-turn", "30", "--duration", "4",
             "--fps", "60", "--size", "1280x720", "--codec", "hevc", "--orbit", "1", "--speed", "1/10"],
            now: WatchTime(secondsSinceMidnight: 0)).get()
        #expect(fromSheet == fromCommandLine)
    }

    /// A typed length or turn count `--video` would refuse is refused before a movie is made from
    /// it (a NaN length would otherwise trap counting frames).
    @Test func typedNumbersOutOfRangeAreRefused() {
        for (seconds, orbit) in [(0.0, 0.0), (-1, 0), (.nan, 0), (.infinity, 0), (1, 101), (1, -.infinity), (1, .nan)] {
            #expect(VideoExportChoices(seconds: seconds, orbit: orbit).problem != nil, "\(seconds) s, \(orbit) turns")
        }
        #expect(VideoExportChoices(seconds: 0.5, orbit: -100).problem == nil)
    }

    /// Every size and rate the sheet offers makes a movie in every format.
    @Test func everyOfferedChoiceMakesAMovie() {
        for size in VideoExportChoices.sizes {
            for rate in VideoExportChoices.frameRates {
                for codec in Movie.Codec.allCases {
                    let choices = VideoExportChoices(framesPerSecond: rate, width: size.width, height: size.height,
                                                     codec: codec)
                    let movie = choices.movie(from: Self.window, output: "/a." + choices.fileExtension)
                    #expect(movie.problem == nil, "\(size) \(rate) \(codec)")
                }
            }
        }
    }

    /// The estimate's line through two timed frames, never sloping down or below zero.
    @Test func theEstimateFitsALineThroughTwoTrials() {
        let fit = ExportEstimate(small: (100, 0.2), large: (400, 0.5))
        #expect(abs(fit.secondsPerPixel - 0.001) < 1e-12)
        #expect(abs(fit.fixedSeconds - 0.1) < 1e-12)
        let jittered = ExportEstimate(small: (100, 0.5), large: (400, 0.4))
        #expect(jittered.secondsPerPixel == 0)
        #expect(jittered.fixedSeconds == 0.4)
    }

    /// Frames drawn: one a movie frame for stills; for the window's look, the warm-up run and the
    /// window frames between movie frames too, as `Movie.write` draws them.
    @Test func framesDrawnFollowTheMovie() {
        var choices = VideoExportChoices(seconds: 2, framesPerSecond: 30)
        #expect(ExportEstimate.framesDrawn(for: choices.movie(from: Self.window, output: "/a.mp4")) == 60)
        choices.quality = .window
        let window = choices.movie(from: Self.window, output: "/a.mp4")
        #expect(window.windowFramesPerFrame == 4)
        #expect(ExportEstimate.framesDrawn(for: window) == RenderCommand.windowFrames + 59 * 4)
        let estimate = ExportEstimate(small: (0, 0.01), large: (1920 * 1080, 0.01))
        #expect(abs(estimate.seconds(for: window) - 0.01 * Double(60 + 59 * 4)) < 1e-9)
    }

    @Test func estimatesReadPlainly() {
        #expect(ExportEstimate.durationText(0.2) == "about 1 s")
        #expect(ExportEstimate.durationText(40) == "about 40 s")
        #expect(ExportEstimate.durationText(92) == "about 1 min 32 s")
        #expect(ExportEstimate.durationText(7500) == "about 2 h 5 min")
        // Ten seconds of full HD H.264: about 6 MB still, 30 MB turning (the measured rates).
        let still = VideoExportChoices().movie(from: Self.window, output: "/a.mp4")
        let turning = VideoExportChoices(orbit: 1).movie(from: Self.window, output: "/a.mp4")
        #expect(abs(ExportEstimate.bytes(for: still) / 1_000_000 - 5.6) < 0.1)
        #expect(abs(ExportEstimate.bytes(for: turning) / 1_000_000 - 29.9) < 0.1)
    }
}

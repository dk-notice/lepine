import Foundation
import Testing
@testable import LepineApp
import Movement

/// `--video`'s command line and the moment and camera of each frame (step 17a).
@Suite struct VideoCommandTests {
    static let now = WatchTime(secondsSinceMidnight: 3 * 3600)

    func movie(_ arguments: [String]) -> Movie? {
        try? VideoCommand.parse(arguments, now: Self.now).get()
    }

    /// Without options: ten seconds at 30 a second, H.264, full HD, starting now, real time, no orbit.
    @Test func plainVideoIsTenSecondsOfFullHDAtRealTimeFromNow() throws {
        let plain = try #require(movie(["--video", "a.mp4"]))
        #expect(plain.frameCount == 300)
        #expect(plain.codec == .h264)
        #expect((plain.picture.width, plain.picture.height) == (1920, 1080))
        #expect(plain.start == Self.now)
        #expect(plain.speed == .realTime)
        #expect(plain.orbit == 0)
    }

    /// Every `--render` option but the output reaches each frame: here the time, size, view and lighting.
    @Test func stillOptionsReachEveryFrame() throws {
        let video = try #require(movie(["--video", "a.mov", "--time", "10:08:30", "--size", "640x400",
                                        "--view", "dial", "--ray-tracing", "window", "--fps", "24"]))
        #expect(video.start.secondsSinceMidnight == 10 * 3600 + 8 * 60 + 30)
        #expect((video.picture.width, video.picture.height) == (640, 400))
        #expect(video.picture.view == .dial)
        #expect(video.picture.lighting == .live(.accumulation))
        #expect(video.framesPerSecond == 24)
        #expect(video.picture.output == "a.mov")
    }

    /// Bad values, a still's own output, a missing file and a wrong extension are refused, the
    /// wrong extension with its reason.
    @Test func badCommandLinesAreRefused() {
        let refused: [[String]] = [
            ["--video"], ["--video", "--fps", "30"], ["--video", "a.mp4", "--render", "b.png"],
            ["--video", "a.mp4", "--fps", "0"], ["--video", "a.mp4", "--fps", "121"], ["--video", "a.mp4", "--fps", "2.5"],
            ["--video", "a.mp4", "--duration", "0"], ["--video", "a.mp4", "--duration", "1e1"],
            ["--video", "a.mp4", "--duration", "-3"], ["--video", "a.mp4", "--codec", "av1"],
            ["--video", "a.mp4", "--speed", "2"], ["--video", "a.mp4", "--orbit", "inf"],
            ["--video", "a.mp4", "--samples", "0"], ["--video", "a.mp4", "--size", "641x400"],
            ["--video", "a.mp4", "--codec", "prores"], ["--video", "a.png"], ["--video", "a.mp4", "--duration", "4000"],
            ["--video", "a.mp4", "--video", "b.mp4"], ["--video", "a.mp4", "--duration", "100000000000000000000000"],
        ]
        for arguments in refused {
            #expect(movie(arguments) == nil, "\(arguments)")
        }
        #expect(throws: VideoCommand.Refusal(reason: "H.264 is written to a .mp4 or .mov file")) {
            try VideoCommand.parse(["--video", "a.png"], now: Self.now).get()
        }
        // An odd size is fine for ProRes, which keeps every pixel's color.
        #expect(movie(["--video", "a.mov", "--codec", "prores", "--size", "641x401"]) != nil)
    }

    /// Frame n is n ÷ rate seconds of movie after the start, times the speed: at 1/10 speed and
    /// 30 a second, frame 300 is one watch second on; paused, every frame shows the start.
    @Test func eachFrameShowsItsOwnMoment() throws {
        let slow = try #require(movie(["--video", "a.mp4", "--time", "10:00:00", "--speed", "1/10"]))
        #expect(abs(slow.time(atFrame: 300).secondsSinceMidnight - (36000 + 1)) < 1e-9)
        #expect(slow.time(atFrame: 0) == slow.start)
        let fast = try #require(movie(["--video", "a.mp4", "--time", "23:59:00", "--speed", "3600", "--duration", "1"]))
        // An hour a second runs past midnight onto the next day's dial.
        #expect(abs(fast.time(atFrame: 30).secondsSinceMidnight - (86340 + 3600 - 86400)) < 1e-6)
        let paused = try #require(movie(["--video", "a.mp4", "--speed", "0"]))
        #expect(paused.time(atFrame: 299) == paused.start)
    }

    /// With `--orbit 1` the camera has turned halfway round at the middle frame and would be back
    /// where it started one frame after the last, so a loop doesn't repeat a frame.
    @Test func orbitTurnsTheCameraOverTheMovie() throws {
        let video = try #require(movie(["--video", "a.mp4", "--orbit", "1", "--duration", "2"]))
        #expect(abs(video.camera(atFrame: 30).yaw - (video.picture.view.yaw + .pi)) < 1e-12)
        #expect(abs(video.camera(atFrame: 60).yaw - (video.picture.view.yaw + 2 * .pi)) < 1e-12)
        #expect(video.camera(atFrame: 0) == video.picture.view)
        let still = try #require(movie(["--video", "a.mp4"]))
        #expect(still.camera(atFrame: 150) == still.picture.view)
    }
}

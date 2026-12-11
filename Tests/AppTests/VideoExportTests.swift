import Foundation
import Testing
@testable import LepineApp
import Movement
import Renderer

/// File → Export Video…'s movie written in the app's way (step 17b): started from the window's
/// picture, one at a time, ending finished or cancelled with nothing left behind; and the trial
/// frames that time the estimate.
@MainActor @Suite(.serialized) struct VideoExportTests {
    /// A small, quick movie from a window at 10:08:30: 320x200, 5 frames at 10 a second, the
    /// window's studio light (no ray tracing), so it takes a fraction of a second.
    func movie(_ name: String) throws -> Movie {
        try FileManager.default.createDirectory(at: MovieTests.folder, withIntermediateDirectories: true)
        let window = VideoExportChoices.WindowPicture(
            picture: RenderCommand.parse(["--render", "", "--ray-tracing", "off"])!,
            start: WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30), speed: .realTime)
        let choices = VideoExportChoices(seconds: 0.5, framesPerSecond: 10, width: 320, height: 200, quality: .window)
        return choices.movie(from: window, output: MovieTests.folder.appendingPathComponent(name).path)
    }

    func ended(_ export: VideoExport) async {
        await withCheckedContinuation { continuation in export.whenEnded { continuation.resume() } }
    }

    /// A movie runs to the end, counting its frames, and refuses a second one while it writes.
    @Test func aMovieRunsToTheEndAndIsTheOnlyOne() async throws {
        let (renderer, scene) = try SharedMovement.shared.get()
        let video = try movie("export-finished.mp4")
        try? FileManager.default.removeItem(atPath: video.picture.output)
        let export = try VideoExport.start(video, renderer: renderer, scene: scene)
        #expect(VideoExport.isWriting)
        #expect(throws: MovieWriter.Failure.self) {
            try VideoExport.start(video, renderer: renderer, scene: scene)
        }
        await ended(export)
        #expect(export.outcome == .finished)
        #expect(export.framesDone == 5)
        #expect(!VideoExport.isWriting)
        try await MovieWriter.check(URL(fileURLWithPath: video.picture.output), frames: 5, framesPerSecond: 10)
    }

    /// Cancel ends the movie as cancelled, keeping no file and no partial file.
    @Test func aCancelledExportKeepsNothing() async throws {
        let (renderer, scene) = try SharedMovement.shared.get()
        let video = try movie("export-cancelled.mp4")
        try? FileManager.default.removeItem(atPath: video.picture.output)
        let export = try VideoExport.start(video, renderer: renderer, scene: scene)
        export.cancel()
        await ended(export)
        #expect(export.outcome == .cancelled)
        #expect(export.status.hasPrefix("cancelled"))
        let left = try FileManager.default.contentsOfDirectory(atPath: MovieTests.folder.path)
            .filter { $0.contains("export-cancelled") }
        #expect(left.isEmpty)
    }

    /// The trial frames give a positive, finite time a drawn frame, longer for a ray-traced still
    /// than for a frame in the window's studio light.
    @Test func trialFramesTimeTheMovie() throws {
        let (renderer, scene) = try SharedMovement.shared.get()
        var video = try movie("unused.mp4")
        func secondsPerFrame() throws -> Double {
            try ExportEstimate.measure(video, renderer: renderer, scene: scene).seconds(for: video)
                / Double(ExportEstimate.framesDrawn(for: video))
        }
        let windowLight = try secondsPerFrame()
        video.picture.lighting = .rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel)
        let rayTraced = try secondsPerFrame()
        #expect(windowLight > 0 && windowLight.isFinite)
        #expect(rayTraced > windowLight && rayTraced.isFinite)
    }
}

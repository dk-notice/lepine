import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import LepineApp
import Movement
import Renderer

/// Movies written through Metal and AVFoundation's encoders (step 17a): whole, the right length,
/// showing the same picture as a still, and never left half-written.
@MainActor @Suite(.serialized) struct MovieTests {
    static let shared = Result {
        let renderer = try FrameRenderer()
        return (renderer: renderer, scene: try MovementScene(renderer: renderer))
    }

    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/movie-tests")

    /// A small, quick movie: 16 samples a pixel at 320x200, 10:08:30.
    func movie(_ name: String, _ extra: [String] = []) throws -> Movie {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let path = Self.folder.appendingPathComponent(name).path
        return try VideoCommand.parse(["--video", path, "--size", "320x200", "--samples", "16",
                                       "--time", "10:08:30", "--fps", "10", "--duration", "0.5"] + extra,
                                      now: WatchTime(secondsSinceMidnight: 0)).get()
    }

    /// Each codec's movie holds every frame and lasts frames ÷ rate seconds.
    @Test(arguments: Movie.Codec.allCases)
    func aMovieHoldsEveryFrameForItsLength(codec: Movie.Codec) async throws {
        let (renderer, scene) = try Self.shared.get()
        let video = try movie("length-\(codec.rawValue).mov", ["--codec", codec.rawValue])
        var reported = 0
        try await video.write(renderer: renderer, scene: scene) { reported = $0 }
        #expect(reported == 5)
        let asset = AVURLAsset(url: URL(fileURLWithPath: video.picture.output))
        #expect(abs(try await asset.load(.duration).seconds - 0.5) < 0.001)
        try await MovieWriter.check(URL(fileURLWithPath: video.picture.output), frames: 5, framesPerSecond: 10)
    }

    /// A frame of the movie, decoded and color-managed into sRGB as a player shows it, matches the
    /// still `--render` draws for the same moment: within the encoder's small loss, and no lighter
    /// or darker overall, which a wrong transfer-curve tag would make it (Foldscape's "QuickTime
    /// gamma shift").
    @Test(arguments: [Movie.Codec.h264, .hevc])
    func aFrameLooksLikeTheStill(codec: Movie.Codec) async throws {
        let (renderer, scene) = try Self.shared.get()
        let video = try movie("look-\(codec.rawValue).mp4", ["--codec", codec.rawValue, "--speed", "1/10"])
        try await video.write(renderer: renderer, scene: scene)
        let frame = 3
        let still = try RenderCommand.frame(video.picture, at: video.time(atFrame: Double(frame)),
                                            view: video.camera(atFrame: Double(frame)), history: nil,
                                            renderer: renderer, scene: scene)
        let decoded = try await Self.decodedFrame(frame, of: video)
        var absolute = 0.0, signed = 0.0
        for (a, b) in zip(decoded, still.bgraBytes).enumerated().filter({ $0.offset % 4 != 3 }).map(\.element) {
            absolute += abs(Double(a) - Double(b))
            signed += Double(a) - Double(b)
        }
        let channels = Double(still.width * still.height * 3)
        // Foldscape measured about 1.7 levels mean at these qualities.
        #expect(absolute / channels < 3, "mean difference \(absolute / channels)")
        #expect(abs(signed / channels) < 1, "mean shift \(signed / channels)")
    }

    /// A movie that fails partway leaves an earlier movie at the same path as it was, and no
    /// half-written file beside it.
    @Test func aCancelledMovieLeavesTheOldOneAlone() async throws {
        let (renderer, scene) = try Self.shared.get()
        let video = try movie("cancelled.mp4")
        let url = URL(fileURLWithPath: video.picture.output)
        try Data("old movie".utf8).write(to: url)
        let task = Task { @MainActor in
            try await video.write(renderer: renderer, scene: scene) { done in
                if done == 2 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: url) == Data("old movie".utf8))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: Self.folder.path)
            .filter { $0.contains("cancelled.partial") }
        #expect(leftovers.isEmpty)
    }

    /// Frame `index` of a written movie as sRGB BGRA bytes, drawn through an sRGB context so the
    /// movie's color tags are applied as a player applies them.
    static func decodedFrame(_ index: Int, of video: Movie) async throws -> [UInt8] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: video.picture.output)))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        // The middle of the frame's time, so rounding can't land on its neighbor.
        let time = CMTime(value: Int64(2 * index + 1), timescale: CMTimeScale(2 * video.framesPerSecond))
        let image = try await generator.image(at: time).image
        let (width, height) = (video.picture.width, video.picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }
}

import AVFoundation
import CoreVideo
import Foundation
import Renderer

/// Writes a `Movie`'s frames into a movie file as they are drawn, with AVFoundation's hardware
/// encoders (step 17a). Adapted from Antikythera's `MovieWriter` (MIT, same owner), itself from
/// Foldscape's, which saved PNG frames first because its frames took seconds each; ours take
/// well under a second, so each goes straight to the encoder.
///
/// **Color:** the frames are 8-bit sRGB. The movie is tagged Rec.709 primaries (the same red,
/// green and blue as sRGB) and matrix, with the **sRGB transfer curve** rather than Rec.709's:
/// tagged with Rec.709's curve, QuickTime shows mid-tones lighter than the frames (Foldscape
/// measured this, its step 14b). `MovieTests` decodes a frame and compares it with the still.
@MainActor
final class MovieWriter {
    struct Failure: Error, Equatable, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    private let movie: Movie
    /// Where the finished movie goes.
    private let url: URL
    /// Where the movie is written until it checks out whole: beside `url`, hidden, so a failed,
    /// cancelled or interrupted movie never replaces a good one.
    private let partialURL: URL
    private let writer: AVAssetWriter
    /// macOS 27's way to feed the encoder: `append` waits until it is ready.
    private let receiver: AVAssetWriterInput.PixelBufferReceiver

    /// Opens the output. A movie already at the path is replaced only once the new one is finished.
    init(_ movie: Movie) throws {
        self.movie = movie
        url = URL(fileURLWithPath: movie.picture.output)
        partialURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.deletingPathExtension().lastPathComponent).partial.\(url.pathExtension)")
        var isFolder: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue {
            throw Failure("\(url.path) is a folder, not a movie file")
        }
        try? FileManager.default.removeItem(at: partialURL)
        let writer = try AVAssetWriter(outputURL: partialURL, fileType: url.pathExtension.lowercased() == "mp4" ? .mp4 : .mov)
        let settings = Self.outputSettings(movie)
        // Settings the encoder can't take (a size past the hardware's limit) make
        // AVAssetWriterInput raise an Objective-C exception, which would crash the app.
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw Failure("\(movie.picture.width)x\(movie.picture.height) is too big for \(movie.codec.label)")
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else { throw Failure("the movie couldn't be written (unsupported settings)") }
        receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: CVPixelBufferCreationAttributes(
            pixelFormatType: CVPixelFormatType(rawValue: kCVPixelFormatType_32BGRA),
            size: CVImageSize(width: movie.picture.width, height: movie.picture.height)))
        do {
            try writer.start()
        } catch {
            throw Failure("the movie couldn't be started (\(error.localizedDescription))")
        }
        writer.startSession(atSourceTime: .zero)
        self.writer = writer
    }

    /// Adds frame `index`, shown from `index ÷ frame rate` seconds.
    func append(_ image: OffscreenImage, index: Int) async throws {
        let buffer = try pixelBuffer(image, pool: receiver.pixelBufferPool)
        try await receiver.append(buffer, with: CMTime(value: Int64(index), timescale: CMTimeScale(movie.framesPerSecond)))
    }

    /// Ends the movie at frames ÷ rate, so the last frame lasts a whole frame, checks it reads
    /// back whole, and only then puts it in place.
    func finish() async throws {
        receiver.finish()
        writer.endSession(atSourceTime: CMTime(value: Int64(movie.frameCount), timescale: CMTimeScale(movie.framesPerSecond)))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw Failure("the movie didn't finish (\(writer.error?.localizedDescription ?? "unknown"))")
        }
        try await Self.check(partialURL, frames: movie.frameCount, framesPerSecond: movie.framesPerSecond)
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: partialURL)
        } else {
            try FileManager.default.moveItem(at: partialURL, to: url)
        }
    }

    /// Removes the half-made movie.
    func discard() {
        if writer.status == .writing { writer.cancelWriting() }
        try? FileManager.default.removeItem(at: partialURL)
    }

    /// The color tags every movie carries (see the type's comment).
    private static let colorProperties: [String: Any] = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]

    /// Constant quality for H.264 and HEVC, so the file's size follows the picture: Foldscape's
    /// values (0.85 and 0.75), measured there to leave an invisible error of about 1.7/255.
    private static func outputSettings(_ movie: Movie) -> [String: Any] {
        var settings: [String: Any] = [
            AVVideoWidthKey: movie.picture.width,
            AVVideoHeightKey: movie.picture.height,
            AVVideoColorPropertiesKey: colorProperties,
        ]
        switch movie.codec {
        case .h264:
            settings[AVVideoCodecKey] = AVVideoCodecType.h264
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoQualityKey: 0.85,
                AVVideoExpectedSourceFrameRateKey: movie.framesPerSecond,
            ] as [String: Any]
        case .hevc:
            settings[AVVideoCodecKey] = AVVideoCodecType.hevc
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoQualityKey: 0.75,
                AVVideoExpectedSourceFrameRateKey: movie.framesPerSecond,
            ] as [String: Any]
        case .prores:
            settings[AVVideoCodecKey] = AVVideoCodecType.proRes422
        }
        return settings
    }

    /// One frame copied into a pixel buffer tagged like the movie, so the encoder's RGB → YCbCr
    /// step uses the Rec.709 matrix and no curve conversion. The frame's bytes are already BGRA.
    private func pixelBuffer(_ image: OffscreenImage, pool: CVMutablePixelBuffer.Pool?) throws -> CVReadOnlyPixelBuffer {
        guard let pool else { throw Failure("the movie couldn't be written (no pixel buffer)") }
        let made = try pool.makeMutablePixelBuffer()
        try made.withUnsafeBuffer { buffer in try Self.copy(image, into: buffer) }
        return CVReadOnlyPixelBuffer(made)
    }

    private static func copy(_ image: OffscreenImage, into buffer: CVPixelBuffer) throws {
        CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
        CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else {
            throw Failure("the movie couldn't be written (no pixel buffer)")
        }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let imageRow = image.width * 4
        image.bgraBytes.withUnsafeBytes { source in
            for row in 0..<image.height {
                (base + row * rowBytes).copyMemory(from: source.baseAddress! + row * imageRow, byteCount: imageRow)
            }
        }
    }

    /// Opens a finished movie and checks it holds `frames` video frames lasting `frames ÷
    /// framesPerSecond` seconds: read back to the end, so a cut-off file fails (Foldscape's check).
    nonisolated static func check(_ url: URL, frames: Int, framesPerSecond: Int) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw Failure("the finished movie has no video track")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        let provider = reader.outputProvider(for: output)
        try reader.start()
        var count = 0
        while let sample = try await provider.next() {
            count += sample.withUnsafeSampleBuffer { CMSampleBufferGetNumSamples($0) }
        }
        guard count == frames else {
            throw Failure("the finished movie holds \(count) of \(frames) frames")
        }
        let duration = try await asset.load(.duration).seconds
        let expected = Double(frames) / Double(framesPerSecond)
        guard abs(duration - expected) < 0.5 / Double(framesPerSecond) else {
            throw Failure("the finished movie lasts \(duration) s instead of \(expected) s")
        }
    }
}

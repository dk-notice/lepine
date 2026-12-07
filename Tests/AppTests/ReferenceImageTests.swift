import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import LepineApp
import Movement
import Renderer

/// The whole scene, as `--render` draws it (`RenderCommand.render`: a still ray-traced, the last of
/// a run of window frames without ray tracing), compared with stored pictures a person has looked at
/// and approved: dial side in each dial style, and the back with and without the frame, at
/// 10:08:30, ray-traced; and the back without ray tracing, with screen-space ambient occlusion
/// (`--ray-tracing off`, the window's look with Lighting → Ray Tracing off) and without
/// (`--ambient-occlusion off`); both with the cast shadows on by default (step 13b-1).
///
/// A mismatch means "look at it", not "it's broken" (CLAUDE.md, "Testing"). The new image and a
/// difference image go to build/reference-images/; replace the stored one only after showing the
/// owner (docs/howto.md, "Writing a test").
///
/// On the main actor so every case can share one scene: building it (every mesh) is most of the
/// time, and the renderer and scene aren't `Sendable`.
@MainActor @Suite(.serialized) struct ReferenceImageTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let name: String
        let view: OrbitCamera
        let dial: Dial.Style
        var showsFrame = true
        var lighting = Lighting.rayTraced(samplesPerPixel: Lighting.stillSamplesPerPixel)
        var testDescription: String { name }
    }

    nonisolated static let cases = [
        Case(name: "dial-ring", view: .dial, dial: .ring),
        Case(name: "dial-full", view: .dial, dial: .full),
        Case(name: "dial-none", view: .dial, dial: .none),
        Case(name: "back-ring", view: .back, dial: .ring),
        Case(name: "back-ring-no-frame", view: .back, dial: .ring, showsFrame: false),
        Case(name: "back-ring-studio", view: .back, dial: .ring, lighting: .studio),
        Case(name: "back-ring-occlusion", view: .back, dial: .ring, lighting: .studioWithOcclusion),
    ]

    /// Small enough to keep the stored files small, large enough to show the printing.
    static let size = (width: 640, height: 400)
    static let time = WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30)

    /// A pixel counts as changed if any channel moves by more than this (out of 255); the image
    /// matches if at most `allowedChangedFraction` of its pixels changed. Loose enough for a GPU
    /// or driver update to shift edge pixels, tight enough that a moved hand or numeral fails.
    static let channelTolerance = 24
    static let allowedChangedFraction = 0.002

    static let referenceFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("References")
    static let outputFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/reference-images")

    /// Built on first use and kept for every case; a failure to build fails each case.
    static let shared = Result {
        let renderer = try FrameRenderer()
        return (renderer: renderer, scene: try MovementScene(renderer: renderer))
    }

    @Test(arguments: cases)
    func sceneMatchesItsReferenceImage(_ testCase: Case) throws {
        let (renderer, scene) = try Self.shared.get()
        let options = RenderCommand.Options(output: "", width: Self.size.width, height: Self.size.height,
                                            time: Self.time.secondsSinceMidnight, view: testCase.view,
                                            dial: testCase.dial, showsFrame: testCase.showsFrame,
                                            finishes: .all, lighting: testCase.lighting)
        let image = try RenderCommand.render(options, at: Self.time, renderer: renderer, scene: scene).image

        try FileManager.default.createDirectory(at: Self.outputFolder, withIntermediateDirectories: true)
        let actualURL = Self.outputFolder.appendingPathComponent("\(testCase.name).png")
        let referenceURL = Self.referenceFolder.appendingPathComponent("\(testCase.name).png")
        guard let reference = Self.readBGRA(referenceURL, width: image.width, height: image.height) else {
            try image.writePNG(to: actualURL)
            Issue.record("No reference image \(referenceURL.lastPathComponent) of the right size. Look at \(actualURL.path); if it's right, copy it to \(Self.referenceFolder.path).")
            return
        }

        var changed = 0
        var difference = [UInt8](repeating: 0, count: image.bgraBytes.count)
        for pixel in 0..<(image.width * image.height) {
            let i = pixel * 4
            let delta = (0..<3).map { abs(Int(image.bgraBytes[i + $0]) - Int(reference[i + $0])) }.max()!
            if delta > Self.channelTolerance { changed += 1 }
            // Difference image: white where they differ, scaled up so small changes show.
            let shade = UInt8(min(255, delta * 4))
            difference[i] = shade; difference[i + 1] = shade; difference[i + 2] = shade; difference[i + 3] = 255
        }
        let fraction = Double(changed) / Double(image.width * image.height)
        if fraction > Self.allowedChangedFraction {
            try image.writePNG(to: actualURL)
            try OffscreenImage(width: image.width, height: image.height, bgraBytes: difference)
                .writePNG(to: Self.outputFolder.appendingPathComponent("\(testCase.name)-difference.png"))
            Issue.record("\(testCase.name): \(changed) pixels (\(String(format: "%.2f", fraction * 100))%) differ from the reference. Look at \(actualURL.path) and its -difference.png.")
        }
    }

    /// A PNG's pixels as sRGB BGRA bytes, the layout of `OffscreenImage`; nil if it's missing or
    /// another size.
    static func readBGRA(_ url: URL, width: Int, height: Int) -> [UInt8]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == width, image.height == height,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: colorSpace,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? bytes : nil
    }
}

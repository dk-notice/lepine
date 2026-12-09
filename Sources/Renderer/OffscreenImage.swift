import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

/// One frame rendered without a window: the pixels, readable for tests and writable as a PNG
/// (the `--render` command).
public struct OffscreenImage: Sendable {
    public let width: Int
    public let height: Int
    /// BGRA, 8 bits per channel, sRGB-encoded, rows top to bottom with no padding.
    public let bgraBytes: [UInt8]
    /// How long the GPU worked on the frame, in seconds (each command buffer's start to end,
    /// added up); zero for an image not rendered. A debugging aid for timing window frames.
    public var gpuTime: Double = 0

    /// Also for images made from pixels directly, such as a test's difference image.
    public init(width: Int, height: Int, bgraBytes: [UInt8]) {
        precondition(bgraBytes.count == width * height * 4, "image: wrong number of bytes")
        self.width = width
        self.height = height
        self.bgraBytes = bgraBytes
    }

    /// The sRGB color of one pixel, (0, 0) at the top left.
    public func pixel(x: Int, y: Int) -> (red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) {
        let i = (y * width + x) * 4
        return (bgraBytes[i + 2], bgraBytes[i + 1], bgraBytes[i], bgraBytes[i + 3])
    }

    public func writePNG(to url: URL) throws {
        guard let provider = CGDataProvider(data: Data(bgraBytes) as CFData),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                  bytesPerRow: width * 4, space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue
                      | CGImageAlphaInfo.premultipliedFirst.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let destination = CGImageDestinationCreateWithURL(
                  url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw RendererError.imageWriteFailed(url.path) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw RendererError.imageWriteFailed(url.path)
        }
    }
}

extension FrameRenderer {
    /// Renders `scene` into a texture of the given size, lit as `lighting` asks, and reads it back.
    /// `antialiasing`, `history`, `liveSamplesPerPixel`, `liveScale`, `effects` and `timingHandler` as for `renderFrame`:
    /// pass the same history to a run of frames to render them as a window would.
    public func renderOffscreen(_ scene: RenderScene, width: Int, height: Int, lighting: Lighting = .studio,
                                antialiasing: Bool = true, history: FrameHistory? = nil,
                                liveSamplesPerPixel: Int = Lighting.liveSamplesPerPixel, liveScale: Double = 1,
                                effects: LightingEffects = .all,
                                timingHandler: (@Sendable (FrameTiming) -> Void)? = nil) throws -> OffscreenImage {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.colorPixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared  // Apple silicon: the CPU reads it directly
        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.depthPixelFormat, width: width, height: height, mipmapped: false)
        depthDescriptor.usage = .renderTarget
        depthDescriptor.storageMode = .memoryless  // lives only in tile memory during the pass
        guard let texture = device.makeTexture(descriptor: descriptor),
              let depth = device.makeTexture(descriptor: depthDescriptor) else {
            throw RendererError.setupFailed("offscreen texture")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.depthAttachment.texture = depth
        let commandBuffers = try renderFrame(scene, into: pass, lighting: lighting, antialiasing: antialiasing,
                                             history: history, liveSamplesPerPixel: liveSamplesPerPixel, liveScale: liveScale,
                                             effects: effects,
                                             timingHandler: timingHandler)
        commandBuffers.last?.waitUntilCompleted()  // one queue: the earlier ones finished first
        if let error = commandBuffers.lazy.compactMap(\.error).first {
            // Marked here as well as in the frame's completion handler, which may not have run
            // yet: a caller drawing the frame again (`GPURetry`) must start the history afresh.
            history?.gpuFailure.record()
            throw RendererError.gpuFailed(GPUFailure.describe(error))
        }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            texture.getBytes(buffer.baseAddress!, bytesPerRow: width * 4,
                             from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        var image = OffscreenImage(width: width, height: height, bgraBytes: bytes)
        image.gpuTime = Self.gpuTime(of: commandBuffers)
        return image
    }
}

extension FrameRenderer {
    /// Copies `target`, the finished picture, into a buffer the CPU can read once `commandBuffer`
    /// completes, and hands it to `handler` as an image: how a window frame is captured exactly as
    /// it is presented (`renderFrame`'s `captureHandler`). Encoded after the tone-mapping pass and
    /// before the present, so it copies what the screen gets.
    func encodeCapture(of target: MTLTexture, into commandBuffer: MTLCommandBuffer, timing: PassTimestamps? = nil,
                       handler: @escaping @Sendable (OffscreenImage?) -> Void) throws {
        guard target.pixelFormat == Self.colorPixelFormat, !target.isFramebufferOnly else {
            throw RendererError.setupFailed("capture: the picture can't be copied")
        }
        let width = target.width, height = target.height
        guard let buffer = device.makeBuffer(length: width * height * 4, options: .storageModeShared),
              let blit = commandBuffer.makeBlitCommandEncoder(.capture, timing: timing) else {
            throw RendererError.setupFailed("capture buffer")
        }
        blit.copy(from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
                  sourceSize: MTLSize(width: width, height: height, depth: 1),
                  to: buffer, destinationOffset: 0, destinationBytesPerRow: width * 4,
                  destinationBytesPerImage: width * height * 4)
        blit.endEncoding()
        // The buffer isn't marked Sendable, but nothing writes to it once the GPU has finished.
        nonisolated(unsafe) let copy = buffer
        commandBuffer.addCompletedHandler { finished in
            // A frame that failed on the GPU (a hang, step 11b) leaves the copy blank: say so
            // rather than hand it over as the picture.
            guard finished.error == nil else { return handler(nil) }
            let bytes = [UInt8](UnsafeRawBufferPointer(start: copy.contents(), count: width * height * 4))
            handler(OffscreenImage(width: width, height: height, bgraBytes: bytes))
        }
    }
}

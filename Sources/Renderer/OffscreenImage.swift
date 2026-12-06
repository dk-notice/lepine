import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

/// One frame rendered without a window: the pixels, readable for tests and writable as a PNG
/// (the `--render` command).
public struct OffscreenImage {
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
    /// `antialiasing` and `history` as for `renderFrame`: pass the same history to a run of frames
    /// to render them as a window would.
    public func renderOffscreen(_ scene: RenderScene, width: Int, height: Int, lighting: Lighting = .studio,
                                antialiasing: Bool = true, history: FrameHistory? = nil) throws -> OffscreenImage {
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
                                             history: history)
        commandBuffers.last?.waitUntilCompleted()  // one queue: the earlier ones finished first
        if let error = commandBuffers.lazy.compactMap(\.error).first {
            throw RendererError.gpuFailed(error.localizedDescription)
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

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
    /// Renders one frame into a texture of the given size and reads it back.
    public func renderOffscreen(width: Int, height: Int) throws -> OffscreenImage {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.colorPixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared  // Apple silicon: the CPU reads it directly
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw RendererError.setupFailed("offscreen texture")
        }
        let residency = try device.makeResidencySet(descriptor: MTLResidencySetDescriptor())
        residency.addAllocation(texture)
        residency.commit()
        addResidencySet(residency)
        defer { removeResidencySet(residency) }

        let pass = MTL4RenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        let frame = try renderFrame(into: pass)
        try waitUntilFinished(frame: frame)

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            texture.getBytes(buffer.baseAddress!, bytesPerRow: width * 4,
                             from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return OffscreenImage(width: width, height: height, bgraBytes: bytes)
    }
}

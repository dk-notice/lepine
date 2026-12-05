import Metal

/// Draws frames with Metal (the Metal 3 API: `MTLCommandQueue` and `MTLCommandBuffer`; see
/// CLAUDE.md, "Architecture"). Owns the device and the command queue, and encodes one frame into
/// whatever render pass it is given: a window's drawable or an offscreen texture.
///
/// Step 1 draws only the background; later steps add meshes.
public final class FrameRenderer {
    /// Both the window and offscreen images use an sRGB format, so the GPU works in linear color
    /// and converts on write (needed for correct lighting from step 7).
    public static let colorPixelFormat = MTLPixelFormat.bgra8Unorm_srgb

    /// The plain background behind the movement: a neutral dark gray, sRGB (30, 30, 32).
    /// Stored as sRGB bytes; `backgroundClearColor` converts them to linear, because the GPU
    /// writes sRGB render targets from linear values.
    public static let backgroundSRGB: (red: UInt8, green: UInt8, blue: UInt8) = (30, 30, 32)

    public let device: MTLDevice
    let commandQueue: MTLCommandQueue

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RendererError.noMetalDevice }
        guard device.supportsFamily(.metal3) else { throw RendererError.noMetal3 }
        guard let queue = device.makeCommandQueue() else {
            throw RendererError.setupFailed("command queue")
        }
        self.device = device
        self.commandQueue = queue
    }

    /// Encodes one frame into `pass` and commits it; with a `drawable`, presents it. Returns the
    /// command buffer, so a caller that reads the result can wait for it.
    ///
    /// No frame-pacing code is needed: nothing the GPU reads is rewritten between frames, and a
    /// window's drawable pool already limits how far the CPU can run ahead.
    @discardableResult
    public func renderFrame(into pass: MTLRenderPassDescriptor, drawable: MTLDrawable? = nil) throws -> MTLCommandBuffer {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw RendererError.setupFailed("command buffer")
        }
        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.storeAction = .store
        color.clearColor = Self.backgroundClearColor
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw RendererError.setupFailed("render encoder")
        }
        encoder.endEncoding()
        if let drawable { commandBuffer.present(drawable) }
        commandBuffer.commit()
        return commandBuffer
    }

    static var backgroundClearColor: MTLClearColor {
        let (r, g, b) = backgroundSRGB
        return MTLClearColor(red: linear(fromSRGB: r), green: linear(fromSRGB: g),
                             blue: linear(fromSRGB: b), alpha: 1)
    }

    /// The standard sRGB decoding curve (IEC 61966-2-1).
    static func linear(fromSRGB value: UInt8) -> Double {
        let c = Double(value) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
}

public enum RendererError: Error, CustomStringConvertible {
    case noMetalDevice
    case noMetal3
    case setupFailed(String)
    case gpuFailed(String)
    case imageWriteFailed(String)

    public var description: String {
        switch self {
        case .noMetalDevice: "No Metal device found."
        case .noMetal3: "This Mac's GPU doesn't support Metal 3 (Apple silicon is needed)."
        case .setupFailed(let what): "Metal setup failed: couldn't create the \(what)."
        case .gpuFailed(let reason): "The GPU couldn't finish the frame: \(reason)"
        case .imageWriteFailed(let path): "Couldn't write the image to \(path)."
        }
    }
}

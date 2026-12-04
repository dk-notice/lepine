import Metal

/// Draws frames with Metal 4: owns the device, the command queue and the per-frame command
/// allocators, and encodes one frame into whatever render pass it is given (a window's drawable
/// or an offscreen texture).
///
/// Step 1 draws only the background; later steps add meshes.
public final class FrameRenderer {
    /// Frames the CPU may encode ahead of the GPU. Each has its own command allocator, which is
    /// reused only after the GPU has finished that frame (tracked by `frameEvent`).
    static let maxFramesInFlight = 3

    /// Both the window and offscreen images use an sRGB format, so the GPU works in linear color
    /// and converts on write (needed for correct lighting from step 7).
    public static let colorPixelFormat = MTLPixelFormat.bgra8Unorm_srgb

    /// The plain background behind the movement: a neutral dark gray, sRGB (30, 30, 32).
    /// Stored as sRGB bytes; `backgroundClearColor` converts them to linear, because the GPU
    /// writes sRGB render targets from linear values.
    public static let backgroundSRGB: (red: UInt8, green: UInt8, blue: UInt8) = (30, 30, 32)

    public let device: MTLDevice
    let commandQueue: MTL4CommandQueue
    private let allocators: [MTL4CommandAllocator]
    /// Signaled with each frame's number when the GPU finishes it.
    private let frameEvent: MTLSharedEvent
    private var frameNumber: UInt64 = 0

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RendererError.noMetalDevice }
        guard device.supportsFamily(.metal4) else { throw RendererError.noMetal4 }
        guard let queue = device.makeMTL4CommandQueue(),
              let event = device.makeSharedEvent() else { throw RendererError.setupFailed("command queue") }
        var allocators: [MTL4CommandAllocator] = []
        for _ in 0..<Self.maxFramesInFlight {
            guard let allocator = device.makeCommandAllocator() else {
                throw RendererError.setupFailed("command allocator")
            }
            allocators.append(allocator)
        }
        self.device = device
        self.commandQueue = queue
        self.allocators = allocators
        self.frameEvent = event
    }

    /// Metal 4 needs every resource the GPU touches to be in a residency set known to the queue
    /// or the command buffer, render targets included.
    public func addResidencySet(_ set: MTLResidencySet) {
        commandQueue.addResidencySet(set)
    }

    public func removeResidencySet(_ set: MTLResidencySet) {
        commandQueue.removeResidencySet(set)
    }

    /// Encodes one frame into `pass` and commits it. With a `drawable`, the frame waits for it
    /// and presents it. Returns the frame's number, for `waitUntilFinished(frame:)`.
    @discardableResult
    public func renderFrame(into pass: MTL4RenderPassDescriptor, drawable: MTLDrawable? = nil) throws -> UInt64 {
        frameNumber += 1
        let frame = frameNumber
        // Reuse this slot's allocator only once the GPU is done with the frame that last used it.
        if frame > UInt64(Self.maxFramesInFlight) {
            try waitUntilFinished(frame: frame - UInt64(Self.maxFramesInFlight))
        }
        let allocator = allocators[Int(frame % UInt64(Self.maxFramesInFlight))]
        allocator.reset()

        guard let commandBuffer = device.makeCommandBuffer() else {
            throw RendererError.setupFailed("command buffer")
        }
        commandBuffer.beginCommandBuffer(allocator: allocator)

        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.storeAction = .store
        color.clearColor = Self.backgroundClearColor
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw RendererError.setupFailed("render encoder")
        }
        encoder.endEncoding()
        commandBuffer.endCommandBuffer()

        if let drawable { commandQueue.waitForDrawable(drawable) }
        commandQueue.commit([commandBuffer])
        if let drawable {
            commandQueue.signalDrawable(drawable)
            drawable.present()
        }
        commandQueue.signalEvent(frameEvent, value: frame)
        return frame
    }

    /// Blocks until the GPU has finished frame `frame`. Throws after 10 seconds rather than
    /// reuse an allocator, or read a texture, that the GPU may still be using.
    public func waitUntilFinished(frame: UInt64) throws {
        guard frameEvent.wait(untilSignaledValue: frame, timeoutMS: 10_000) else {
            throw RendererError.gpuTimeout
        }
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
    case noMetal4
    case setupFailed(String)
    case imageWriteFailed(String)
    case gpuTimeout

    public var description: String {
        switch self {
        case .noMetalDevice: "No Metal device found."
        case .noMetal4: "This Mac's GPU doesn't support Metal 4 (Apple silicon is needed)."
        case .setupFailed(let what): "Metal setup failed: couldn't create the \(what)."
        case .imageWriteFailed(let path): "Couldn't write the image to \(path)."
        case .gpuTimeout: "The GPU didn't finish a frame within 10 seconds."
        }
    }
}

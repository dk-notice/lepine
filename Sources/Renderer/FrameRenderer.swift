import Foundation
import Geometry
import Metal
import simd

/// Draws frames with Metal (the Metal 3 API: `MTLCommandQueue` and `MTLCommandBuffer`; see
/// CLAUDE.md, "Architecture"). Owns the device, the command queue, the shader pipeline and the
/// uploaded meshes, and draws a `RenderScene` into whatever render pass it is given: a window's
/// drawable or an offscreen texture.
public final class FrameRenderer {
    /// Both the window and offscreen images use an sRGB format, so the GPU works in linear color
    /// and converts on write (needed for correct lighting from step 7).
    public static let colorPixelFormat = MTLPixelFormat.bgra8Unorm_srgb
    public static let depthPixelFormat = MTLPixelFormat.depth32Float

    /// The plain background behind the movement: a neutral dark gray, sRGB (30, 30, 32).
    /// Stored as sRGB bytes; `backgroundClearColor` converts them to linear, because the GPU
    /// writes sRGB render targets from linear values.
    public static let backgroundSRGB: (red: UInt8, green: UInt8, blue: UInt8) = (30, 30, 32)

    /// Towards the key light: from the upper left, in front of the scene (+Z, the camera's side).
    static let lightDirection = simd_normalize(SIMD3<Float>(-0.4, 0.6, 0.7))

    public let device: MTLDevice
    let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private var meshes: [GPUMesh] = []

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RendererError.noMetalDevice }
        guard device.supportsFamily(.metal3) else { throw RendererError.noMetal3 }
        guard let queue = device.makeCommandQueue() else {
            throw RendererError.setupFailed("command queue")
        }
        // Shaders.metal is compiled at build time into this module's resource bundle.
        let library = try device.makeDefaultLibrary(bundle: Bundle.module)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "meshVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "meshFragment")
        descriptor.colorAttachments[0].pixelFormat = Self.colorPixelFormat
        descriptor.depthAttachmentPixelFormat = Self.depthPixelFormat
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        guard let depthState = device.makeDepthStencilState(descriptor: depth) else {
            throw RendererError.setupFailed("depth state")
        }
        self.device = device
        self.commandQueue = queue
        self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        self.depthState = depthState
    }

    /// Copies a mesh to the GPU once; draw it by its handle in any later frame.
    public func upload(_ mesh: Mesh) throws -> MeshHandle {
        meshes.append(try GPUMesh(mesh, device: device))
        return MeshHandle(index: meshes.count - 1)
    }

    /// Draws `scene` into `pass` and commits it; with a `drawable`, presents it. The pass needs a
    /// color and a depth attachment. Returns the command buffer, so a caller that reads the
    /// result can wait for it.
    ///
    /// No frame-pacing code is needed: nothing the GPU reads is rewritten between frames (the
    /// per-frame values are copied in with each draw call), and a window's drawable pool already
    /// limits how far the CPU can run ahead.
    @discardableResult
    public func renderFrame(_ scene: RenderScene, into pass: MTLRenderPassDescriptor,
                            drawable: MTLDrawable? = nil) throws -> MTLCommandBuffer {
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            throw RendererError.setupFailed("command buffer")
        }
        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.storeAction = .store
        color.clearColor = Self.backgroundClearColor
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let target = color.texture,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw RendererError.setupFailed("render encoder")
        }

        let aspectRatio = Float(target.width) / Float(max(target.height, 1))
        var frame = FrameUniforms(
            viewProjection: scene.camera.projectionMatrix(aspectRatio: aspectRatio) * scene.camera.viewMatrix,
            cameraPosition: scene.camera.position,
            lightDirection: Self.lightDirection)
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)  // meshes are closed, so back faces are never seen
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        for item in scene.items {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, baseColor: item.baseColor)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount,
                                          indexType: .uint32, indexBuffer: mesh.indices,
                                          indexBufferOffset: 0)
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

/// Twins of the structs in Shaders.metal; field order and types must match.
struct FrameUniforms {
    var viewProjection: simd_float4x4
    var cameraPosition: SIMD3<Float>
    var lightDirection: SIMD3<Float>
}

struct DrawUniforms {
    var model: simd_float4x4
    var baseColor: SIMD3<Float>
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

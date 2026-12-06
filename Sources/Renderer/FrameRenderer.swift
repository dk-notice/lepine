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

    /// The scene is drawn first into this high-range format, in the light's own units, then
    /// tone-mapped into the sRGB target: the studio's lamps reflect hundreds of times brighter
    /// than the walls.
    static let scenePixelFormat = MTLPixelFormat.rgba16Float

    /// How the studio is turned about +Y (the camera's up), and how bright it is taken to be
    /// before tone mapping. Chosen by eye from renders at turns 0 to 4.7 and exposures 1 to 1.3:
    /// at 0 the polished winding wheels mirror the dark studio and come out black from the back;
    /// at 1.0 they and the bridges catch the white backdrop, and the dial still reads white
    /// (step 7a).
    static let environmentTurn: Float = 1.0
    static let exposure: Float = 1.15

    public let device: MTLDevice
    let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let toneMapPipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let environment: StudioEnvironment
    private let library: MTLLibrary
    private var meshes: [GPUMesh] = []
    /// Made on the first ray-traced frame, so a window that never asks for it pays nothing.
    private var rayTracing: RayTracedLighting?
    /// Made on the first frame lit with occlusion, likewise.
    private var occlusion: ScreenSpaceOcclusion?
    /// The high-range images drawn into, by size: one per window size in use.
    private var sceneTargets: [SIMD2<Int>: MTLTexture] = [:]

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
        descriptor.colorAttachments[0].pixelFormat = Self.scenePixelFormat
        descriptor.depthAttachmentPixelFormat = Self.depthPixelFormat
        let toneMap = MTLRenderPipelineDescriptor()
        toneMap.vertexFunction = library.makeFunction(name: "screenVertex")
        toneMap.fragmentFunction = library.makeFunction(name: "toneMapFragment")
        toneMap.colorAttachments[0].pixelFormat = Self.colorPixelFormat
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        guard let depthState = device.makeDepthStencilState(descriptor: depth) else {
            throw RendererError.setupFailed("depth state")
        }
        self.device = device
        self.commandQueue = queue
        self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        self.toneMapPipeline = try device.makeRenderPipelineState(descriptor: toneMap)
        self.depthState = depthState
        self.library = library
        self.environment = try StudioEnvironment(device: device, queue: queue, library: library)
    }

    /// Copies a mesh to the GPU once; draw it by its handle in any later frame.
    public func upload(_ mesh: Mesh) throws -> MeshHandle {
        meshes.append(try GPUMesh(mesh, device: device))
        return MeshHandle(index: meshes.count - 1)
    }

    /// Draws `scene` into `pass` lit as `lighting` asks, and commits it; with a `drawable`,
    /// presents it. The pass needs a color and a depth attachment. Returns the command buffers
    /// committed, in order, so a caller that reads the result can wait for the last and check
    /// each for errors.
    ///
    /// `history` is the window's own record of its previous frame. `Lighting.live` needs it for
    /// motion vectors and the denoiser (without one, each frame starts afresh); any other
    /// lighting makes it forget, so a later live frame doesn't take a stale frame for the last.
    ///
    /// The scene is lit into a high-range image (with the studio alone, with ambient occlusion, or
    /// ray-traced; the pass's
    /// depth attachment is used for either), then one screen-covering triangle tone-maps it into
    /// the pass's color attachment. Pixels nothing covered get the background color exactly.
    ///
    /// No frame-pacing code is needed: the per-frame values are copied in with each draw call or
    /// put in new buffers each frame; the images drawn into are kept per size and reused, but
    /// one command queue with Metal's hazard tracking runs frames in order; and a window's
    /// drawable pool already limits how far the CPU can run ahead.
    ///
    /// `gpuTimeHandler`, if given, is called once the GPU has finished the frame, with how long
    /// it worked on it (`gpuTime(of:)`), on a thread of Metal's choosing: a window reads its frame
    /// times this way without waiting for the frame.
    @discardableResult
    public func renderFrame(_ scene: RenderScene, into pass: MTLRenderPassDescriptor, lighting: Lighting = .studio,
                            drawable: MTLDrawable? = nil, history: FrameHistory? = nil,
                            gpuTimeHandler: (@Sendable (Double) -> Void)? = nil) throws -> [MTLCommandBuffer] {
        guard let target = pass.colorAttachments[0].texture else {
            throw RendererError.setupFailed("render target")
        }
        let aspectRatio = Float(target.width) / Float(max(target.height, 1))
        let view = scene.camera.viewMatrix
        let projection = scene.camera.projectionMatrix(aspectRatio: aspectRatio)
        var frame = FrameUniforms(
            viewProjection: projection * view,
            cameraPosition: scene.camera.position,
            environmentTurn: Self.environmentTurn,
            prefilteredLevels: Float(environment.prefiltered.mipmapLevelCount))

        let light: MTLTexture
        var commandBuffers: [MTLCommandBuffer]
        var denoisedLight = false
        if case .live = lighting {} else { history?.forget() }
        switch lighting {
        case .studio:
            guard let commandBuffer = commandQueue.makeCommandBuffer() else {
                throw RendererError.setupFailed("command buffer")
            }
            light = try sceneTarget(width: target.width, height: target.height)
            try encodeStudioLight(scene, frame: frame, depth: pass.depthAttachment.texture, into: light,
                                  pipeline: pipeline, commandBuffer: commandBuffer)
            commandBuffers = [commandBuffer]
        case .studioWithOcclusion:
            guard let commandBuffer = commandQueue.makeCommandBuffer() else {
                throw RendererError.setupFailed("command buffer")
            }
            if occlusion == nil { occlusion = try ScreenSpaceOcclusion(device: device, library: library) }
            let occlusion = occlusion!
            try encodeMeshes(scene, frame: frame,
                             pass: try occlusion.distancePass(width: target.width, height: target.height),
                             pipeline: occlusion.distancePipeline, commandBuffer: commandBuffer)
            let occlusionImage = try occlusion.encode(camera: scene.camera, aspectRatio: aspectRatio,
                                                      width: target.width, height: target.height,
                                                      commandBuffer: commandBuffer)
            light = try sceneTarget(width: target.width, height: target.height)
            try encodeStudioLight(scene, frame: frame, depth: pass.depthAttachment.texture, into: light,
                                  pipeline: occlusion.occludedPipeline, occlusion: occlusionImage,
                                  commandBuffer: commandBuffer)
            commandBuffers = [commandBuffer]
        case .rayTraced where scene.items.isEmpty, .live where scene.items.isEmpty:
            // Nothing to trace (and no acceleration structure can be built): every pixel is
            // background, as the studio-lit pass gives it.
            return try renderFrame(scene, into: pass, lighting: .studio, drawable: drawable, history: history,
                                   gpuTimeHandler: gpuTimeHandler)
        case .rayTraced(let samplesPerPixel):
            if rayTracing == nil { rayTracing = try RayTracedLighting(device: device, library: library) }
            let request = RayTracedLighting.Request(
                samplesPerPixel: samplesPerPixel, viewProjection: frame.viewProjection,
                previousViewProjection: frame.viewProjection, previousTransforms: scene.items.map(\.transform))
            let targets: RayTracedLighting.Targets
            (targets, commandBuffers) = try rayTracing!.encode(
                scene, meshes: meshes, environment: environment, frame: frame, depth: pass.depthAttachment.texture,
                width: target.width, height: target.height, request: request,
                queue: commandQueue, depthState: depthState)
            light = targets.light
        case .live(let denoiser):
            if rayTracing == nil { rayTracing = try RayTracedLighting(device: device, library: library) }
            let history = history ?? FrameHistory()
            let size = SIMD2(target.width, target.height)
            let transforms = scene.items.map(\.transform)
            let unjittered = frame.viewProjection
            let previous = history.previousFrame(size: size, itemCount: transforms.count, denoiser: denoiser)
            // Nil while the window is being resized (`FrameHistory.metalFX`): shown undenoised.
            let metalFX = denoiser == .metalFX
                ? try history.metalFX(width: target.width, height: target.height, device: device) : nil
            // Jittered only for MetalFX, which turns the moving samples into smooth edges; shown
            // raw or accumulated, the jitter would make every edge shimmer or blur.
            let jitter = metalFX != nil ? history.jitter : .zero
            frame.viewProjection = Self.jittered(projection, by: jitter, width: target.width, height: target.height) * view
            let request = RayTracedLighting.Request(
                samplesPerPixel: Lighting.liveSamplesPerPixel,
                sequenceOffset: Int(history.frameIndex) * Lighting.liveSamplesPerPixel, live: true,
                backgroundLight: metalFX != nil ? Self.backgroundLight : nil,
                writesStudioLight: denoiser == .accumulation, viewProjection: unjittered,
                previousViewProjection: previous?.viewProjection ?? unjittered,
                previousTransforms: previous?.transforms ?? transforms)
            let targets: RayTracedLighting.Targets
            (targets, commandBuffers) = try rayTracing!.encode(
                scene, meshes: meshes, environment: environment, frame: frame, depth: pass.depthAttachment.texture,
                width: target.width, height: target.height, request: request,
                queue: commandQueue, depthState: depthState)
            if denoiser == .accumulation {
                let accumulation = try history.accumulation(width: target.width, height: target.height, device: device)
                try accumulation.encode(targets, reset: previous == nil, pipeline: rayTracing!.accumulatePipeline,
                                        into: commandBuffers.last!)
                light = accumulation.light
            } else if let metalFX {
                metalFX.encode(targets, jitter: jitter, view: view, projection: projection,
                               resetHistory: previous == nil, into: commandBuffers.last!)
                light = metalFX.output
                denoisedLight = true
            } else {
                light = targets.liveLight
            }
            history.record(viewProjection: unjittered, transforms: transforms, size: size, denoiser: denoiser)
        }

        let commandBuffer = commandBuffers.last!
        let screenPass = MTLRenderPassDescriptor()
        screenPass.colorAttachments[0].texture = target
        screenPass.colorAttachments[0].loadAction = .dontCare  // every pixel is written
        screenPass.colorAttachments[0].storeAction = .store
        guard let toneEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: screenPass) else {
            throw RendererError.setupFailed("tone-mapping encoder")
        }
        let clear = Self.backgroundClearColor
        var tone = ToneUniforms(exposure: Self.exposure,
                                background: SIMD3(Float(clear.red), Float(clear.green), Float(clear.blue)),
                                fromDenoiser: denoisedLight ? 1 : 0)
        toneEncoder.setRenderPipelineState(toneMapPipeline)
        toneEncoder.setFragmentTexture(light, index: 0)
        toneEncoder.setFragmentBytes(&tone, length: MemoryLayout<ToneUniforms>.stride, index: 0)
        toneEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        toneEncoder.endEncoding()

        if let drawable { commandBuffer.present(drawable) }
        if let gpuTimeHandler {
            // Added before the commit, as Metal requires. One queue runs the buffers in order, so
            // when the last completes the earlier ones (already committed) have finished too.
            // Metal's protocols aren't marked Sendable, but a finished command buffer's times
            // are plain values that no one changes any more, so reading them there is safe. The
            // last buffer comes as the handler's argument: capturing it would make it hold itself.
            nonisolated(unsafe) let earlier = Array(commandBuffers.dropLast())
            commandBuffer.addCompletedHandler { last in
                gpuTimeHandler(Self.gpuTime(of: earlier + [last]))
            }
        }
        commandBuffer.commit()
        return commandBuffers
    }

    /// How long the GPU worked on a frame's finished command buffers, in seconds: each one's start
    /// to end, added up. Gaps between them (when the GPU waited or did other work) don't count.
    public static func gpuTime(of commandBuffers: [MTLCommandBuffer]) -> Double {
        commandBuffers.reduce(0) { $0 + ($1.gpuEndTime - $1.gpuStartTime) }
    }

    /// The step 7a lighting: each mesh lit by the studio alone, into `light`; with the occlusion
    /// pipeline and its `occlusion` image, darkened by it.
    private func encodeStudioLight(_ scene: RenderScene, frame: FrameUniforms, depth: MTLTexture?,
                                   into light: MTLTexture, pipeline: MTLRenderPipelineState,
                                   occlusion: MTLTexture? = nil, commandBuffer: MTLCommandBuffer) throws {
        let lightPass = MTLRenderPassDescriptor()
        lightPass.colorAttachments[0].texture = light
        lightPass.colorAttachments[0].loadAction = .clear
        lightPass.colorAttachments[0].storeAction = .store
        lightPass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        lightPass.depthAttachment.texture = depth
        lightPass.depthAttachment.loadAction = .clear
        lightPass.depthAttachment.storeAction = .dontCare
        lightPass.depthAttachment.clearDepth = 1
        try encodeMeshes(scene, frame: frame, pass: lightPass, pipeline: pipeline, occlusion: occlusion,
                         commandBuffer: commandBuffer)
    }

    /// Draws every item of `scene` into `pass` with a pipeline whose fragment function takes the
    /// studio-lit shading's inputs, or some of them (`meshFragment`, `meshOccludedFragment`, which
    /// also reads `occlusion`, or `meshDistanceFragment`).
    private func encodeMeshes(_ scene: RenderScene, frame: FrameUniforms, pass: MTLRenderPassDescriptor,
                              pipeline: MTLRenderPipelineState, occlusion: MTLTexture? = nil,
                              commandBuffer: MTLCommandBuffer) throws {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw RendererError.setupFailed("render encoder")
        }
        var frame = frame
        var irradiance = environment.irradiance
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depthState)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)  // meshes are closed, so back faces are never seen
        encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&irradiance, length: MemoryLayout<SIMD4<Float>>.stride * irradiance.count, index: 3)
        encoder.setFragmentTexture(environment.prefiltered, index: 0)
        encoder.setFragmentTexture(environment.dfg, index: 1)
        encoder.setFragmentTexture(occlusion, index: 2)
        // The target's size, for reading the half-size occlusion at the right place.
        var targetSize = SIMD2<Float>(Float(pass.colorAttachments[0].texture?.width ?? 1),
                                      Float(pass.colorAttachments[0].texture?.height ?? 1))
        encoder.setFragmentBytes(&targetSize, length: MemoryLayout<SIMD2<Float>>.stride, index: 4)
        for item in scene.items {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, material: item.material)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount,
                                          indexType: .uint32, indexBuffer: mesh.indices,
                                          indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// The high-range image for a target of this size, made on first use. Windows resized many
    /// times would leave old sizes behind, so the cache is emptied when it grows past a few.
    private func sceneTarget(width: Int, height: Int) throws -> MTLTexture {
        let size = SIMD2(width, height)
        if let texture = sceneTargets[size] { return texture }
        if sceneTargets.count >= 4 { sceneTargets.removeAll() }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.scenePixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw RendererError.setupFailed("scene texture")
        }
        sceneTargets[size] = texture
        return texture
    }

    /// `projection` with the image shifted by `jitter` pixels (+x right, +y down, as MetalFX
    /// counts them): a translation in clip space, scaled by w so it is the same at every depth.
    static func jittered(_ projection: simd_float4x4, by jitter: SIMD2<Float>, width: Int, height: Int) -> simd_float4x4 {
        var shift = matrix_identity_float4x4
        shift.columns.3 = SIMD4(2 * jitter.x / Float(width), -2 * jitter.y / Float(height), 0, 1)
        return shift * projection
    }

    /// The light that tone-maps exactly to the background color: the denoiser's output has no
    /// marker for "nothing here", so the background is written into the light itself.
    /// The background is in PBR Neutral's toe (every channel under 0.04 linear), where the curve
    /// only subtracts an offset set by the smallest channel x, 6.25 x² less than x: so
    /// x = √(smallest / 6.25), and each channel gets that offset back, all over the exposure.
    static var backgroundLight: SIMD4<Float> {
        let clear = backgroundClearColor
        let target = SIMD3(Float(clear.red), Float(clear.green), Float(clear.blue))
        let smallest = target.min()
        let x = (smallest / 6.25).squareRoot()
        let light = (target + (x - smallest)) / exposure
        return SIMD4(light, 1)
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

/// Twins of the structs in MeshShading.h; field order and types must match.
struct FrameUniforms {
    var viewProjection: simd_float4x4
    var cameraPosition: SIMD3<Float>
    var environmentTurn: Float
    var prefilteredLevels: Float
}

struct DrawUniforms {
    var model: simd_float4x4
    var baseColor: SIMD3<Float>
    var metallic: Float
    var roughness: Float
    var reflectance: Float
    var anisotropy: Float
    var finish: UInt32
    var filmThickness: Float
    var finishCenter: SIMD2<Float>
    var absorption: SIMD3<Float>
    var fluorescence: Float

    init(model: simd_float4x4, material: Material) {
        self.model = model
        baseColor = material.baseColor
        metallic = material.metallic
        roughness = material.roughness
        reflectance = material.reflectance
        anisotropy = material.anisotropy
        finish = material.finish.gpuCode
        filmThickness = material.filmThickness
        finishCenter = material.finish.center
        absorption = material.absorption
        fluorescence = material.fluorescence
    }
}

struct ToneUniforms {
    var exposure: Float
    var background: SIMD3<Float>
    var fromDenoiser: UInt32
}

public enum RendererError: Error, CustomStringConvertible {
    case noMetalDevice
    case noMetal3
    case noRayTracing
    case setupFailed(String)
    case gpuFailed(String)
    case imageWriteFailed(String)

    public var description: String {
        switch self {
        case .noMetalDevice: "No Metal device found."
        case .noMetal3: "This Mac's GPU doesn't support Metal 3 (Apple silicon is needed)."
        case .noRayTracing: "This Mac's GPU doesn't support ray tracing."
        case .setupFailed(let what): "Metal setup failed: couldn't create the \(what)."
        case .gpuFailed(let reason): "The GPU couldn't finish the frame: \(reason)"
        case .imageWriteFailed(let path): "Couldn't write the image to \(path)."
        }
    }
}

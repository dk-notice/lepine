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
    /// The studio-lit pass that also writes motion vectors, for temporal antialiasing.
    private let motionPipeline: MTLRenderPipelineState
    private let toneMapPipeline: MTLRenderPipelineState
    private let resolvePipeline: MTLComputePipelineState
    private let stillSamplePipeline: MTLComputePipelineState
    private let depthState: MTLDepthStencilState
    private let environment: StudioEnvironment
    private let library: MTLLibrary
    private var meshes: [GPUMesh] = []
    /// Made on the first ray-traced frame, so a window that never asks for it pays nothing.
    private var rayTracing: RayTracedLighting?
    /// Made on the first frame lit with occlusion, likewise.
    private var occlusion: ScreenSpaceOcclusion?
    /// Made on the first studio-lit frame with lamp shadows, likewise (step 13b-1).
    private var shadowMaps: ShadowMaps?
    /// Made on the first frame with depth of field, likewise.
    private var depthOfField: DepthOfField?
    /// Times each pass of a window frame that asks for its timing (step 11b); nil on a GPU that
    /// can't sample timestamps at stage boundaries.
    private lazy var passTimer = PassTimer(device: device)
    /// The high-range images drawn into, by size: one per window size in use.
    private var sceneTargets: [SIMD2<Int>: MTLTexture] = [:]
    /// A supersampled still's sum (32-bit floats), by size.
    private var stillSums: [SIMD2<Int>: MTLTexture] = [:]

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
        descriptor.fragmentFunction = try ShadowMaps.studioFunction("meshFragment", castShadows: false, library: library)
        descriptor.colorAttachments[0].pixelFormat = Self.scenePixelFormat
        descriptor.depthAttachmentPixelFormat = Self.depthPixelFormat
        let motion = MTLRenderPipelineDescriptor()
        motion.vertexFunction = library.makeFunction(name: "surfaceVertex")
        motion.fragmentFunction = try ShadowMaps.studioFunction("meshMotionFragment", castShadows: false, library: library)
        Self.addMotionTargets(to: motion)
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
        guard let resolve = library.makeFunction(name: "resolveAntialiasing"),
              let stillSample = library.makeFunction(name: "addStillSample") else {
            throw RendererError.setupFailed("antialiasing functions")
        }
        self.device = device
        self.commandQueue = queue
        self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        self.motionPipeline = try device.makeRenderPipelineState(descriptor: motion)
        self.toneMapPipeline = try device.makeRenderPipelineState(descriptor: toneMap)
        self.resolvePipeline = try device.makeComputePipelineState(function: resolve)
        self.stillSamplePipeline = try device.makeComputePipelineState(function: stillSample)
        self.depthState = depthState
        self.library = library
        self.environment = try StudioEnvironment(device: device, queue: queue, library: library)
    }

    /// Waits until every command buffer committed so far has finished: the one queue completes
    /// them in order, so an empty one committed now completes after them. For offscreen stills
    /// drawn between a window's frames (a movie from the app, step 17b): a still's tracing
    /// overlapping a window frame still on the GPU is the overlap behind the GPU hangs in
    /// `docs/bugs.md`.
    public func waitUntilIdle() {
        guard let commandBuffer = commandQueue.makeReportingCommandBuffer() else { return }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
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
    /// A frame with a `history` is a window frame: `history` is the window's own record of its
    /// previous frames, for motion vectors, the denoisers and temporal antialiasing. `Lighting.live`
    /// needs one (without one, each frame starts afresh); a `Lighting.rayTraced` frame is always a
    /// still, and makes it forget, so a later window frame doesn't take a stale frame for the last.
    ///
    /// `antialiasing` smooths edges (step 7d-1): a window frame by temporal antialiasing, the
    /// camera shifted a little each frame and the frames blended (studio-lit, with ambient
    /// occlusion, or ray-traced with accumulation; MetalFX does that itself, and None stays raw);
    /// a still by supersampling, drawn at several points in each pixel and
    /// averaged (`Supersampling`).
    ///
    /// With `scene.camera.fNumber` set, the light is blurred by depth of field after any
    /// antialiasing, the blur blended in by the tone-mapping pass (`DepthOfField`, step 7d-2).
    ///
    /// The scene is lit into a high-range image (with the studio alone, with ambient occlusion, or
    /// ray-traced; the pass's
    /// depth attachment is used for either), then one screen-covering triangle tone-maps it into
    /// the pass's color attachment. Pixels nothing covered get the background color exactly.
    ///
    /// No code is needed to keep the CPU and GPU from using the same memory at once (presentation
    /// pacing is the caller's, below): the per-frame values are copied in with each draw call or
    /// put in new buffers each frame; the images drawn into are kept per size and reused, but
    /// one command queue with Metal's hazard tracking runs frames in order; and a window's
    /// drawable pool already limits how far the CPU can run ahead.
    ///
    /// `timingHandler`, if given, is called once the GPU has finished the frame, with how long
    /// it worked on it (`gpuTime(of:)`) and on each named pass (`PassTimer`), on a thread of
    /// Metal's choosing: a window reads its frame times this way without waiting for the frame.
    ///
    /// `liveSamplesPerPixel`: paths a pixel each `Lighting.live` frame traces (step 11b's
    /// measurements, and step 12b's budget). Ignored by other lightings.
    ///
    /// `liveScale`: the share of the target's width and height a `Lighting.live` frame with the
    /// accumulation traces (step 14a, dynamic resolution), from 1 (every pixel) down to a third;
    /// under 1, MetalFX's temporal scaler enlarges the accumulated light to the target's size, in
    /// place of the temporal antialiasing (`TemporalScaler`). Ignored by other lightings and
    /// denoisers.
    ///
    /// `effects`: whether parts are seen in reflections (ray-traced lightings only) and whether the
    /// lamps cast their shadows: aimed shadow rays when ray-traced (step 13a), shadow maps when
    /// studio-lit (step 13b-1) (`LightingEffects`).
    ///
    /// `minimumPresentationInterval`, if given, keeps `drawable` off the screen until that many
    /// seconds after the last frame shown (`present(_:afterMinimumDuration:)`): a window drawing
    /// at less than its display's rate otherwise has frames shown a refresh early or late (seen at
    /// 60 fps on a 120 Hz display, step 11a).
    ///
    /// `captureHandler`, if given, gets a copy of the finished picture (the pass's color
    /// attachment, exactly as presented) once the GPU is done, on a thread of Metal's choosing: the
    /// control channel's screenshots (step 10); nil if the frame failed on the GPU. The attachment
    /// must allow it to be copied from (an `MTKView` with `framebufferOnly` off) and be in
    /// `colorPixelFormat`.
    @discardableResult
    public func renderFrame(_ scene: RenderScene, into pass: MTLRenderPassDescriptor, lighting: Lighting = .studio,
                            antialiasing: Bool = true, drawable: MTLDrawable? = nil,
                            minimumPresentationInterval: Double? = nil, history: FrameHistory? = nil,
                            liveSamplesPerPixel: Int = Lighting.liveSamplesPerPixel, liveScale: Double = 1,
                            effects: LightingEffects = .all,
                            timingHandler: (@Sendable (FrameTiming) -> Void)? = nil,
                            captureHandler: (@Sendable (OffscreenImage?) -> Void)? = nil) throws -> [MTLCommandBuffer] {
        guard let target = pass.colorAttachments[0].texture else {
            throw RendererError.setupFailed("render target")
        }
        for item in scene.items {
            let problems = item.material.problems
            if !problems.isEmpty { throw RendererError.setupFailed("material: \(problems.joined(separator: "; "))") }
        }
        switch lighting {
        case .rayTraced where scene.items.isEmpty, .live where scene.items.isEmpty:
            // Nothing to trace (and no acceleration structure can be built): every pixel is
            // background, as the studio-lit pass gives it.
            return try renderFrame(scene, into: pass, lighting: .studio, antialiasing: antialiasing,
                                   drawable: drawable, minimumPresentationInterval: minimumPresentationInterval,
                                   history: history, timingHandler: timingHandler,
                                   captureHandler: captureHandler)
        default: break
        }
        // Dropped, not handed back, if the frame fails: a ray-traced frame may already have
        // committed buffers that write into it.
        let timing = timingHandler != nil ? passTimer?.begin() : nil
        let width = target.width, height = target.height
        let size = SIMD2(width, height)
        let aspectRatio = Float(width) / Float(max(height, 1))
        let view = scene.camera.viewMatrix
        let projection = scene.camera.projectionMatrix(aspectRatio: aspectRatio)
        let unjittered = projection * view
        var frame = FrameUniforms(
            viewProjection: unjittered,
            cameraPosition: scene.camera.position,
            environmentTurn: Self.environmentTurn,
            lightTurn: scene.lightTurn,
            prefilteredLevels: Float(environment.prefiltered.mipmapLevelCount))
        let transforms = scene.items.map(\.transform)
        let identities = scene.items.map(\.identity)
        let meshIndices = scene.items.map(\.mesh.index)

        var light: MTLTexture
        var commandBuffers: [MTLCommandBuffer]
        // Ray-traced frames only: how many paths the tracer dropped (`FrameTiming.badPaths`).
        var badPaths: MTLBuffer?
        // Whether `light` carries the background itself (MetalFX's output and the antialiased
        // ones) rather than marking uncovered pixels for the tone-mapping pass.
        var carriesBackground = false
        // Each pixel's view depth, for depth of field: a studio-lit picture without antialiasing
        // draws them only when asked (`depthImages`), the others have them anyway.
        var depths: MTLTexture?
        let fNumber = scene.camera.fNumber
        func depthImages() throws -> DepthOfField.Images? {
            guard fNumber != nil else { return nil }
            if depthOfField == nil { depthOfField = try DepthOfField(device: device, library: library) }
            return try depthOfField!.images(width: width, height: height)
        }
        // A still's motion: none, from this frame's camera and transforms.
        let still = MotionUniforms(viewProjection: unjittered, previousViewProjection: unjittered,
                                   previousModel: matrix_identity_float4x4,
                                   targetSize: SIMD2(Float(width), Float(height)))
        func newCommandBuffer() throws -> MTLCommandBuffer {
            guard let commandBuffer = commandQueue.makeReportingCommandBuffer() else {
                throw RendererError.setupFailed("command buffer")
            }
            return commandBuffer
        }
        switch lighting {
        case .studio, .studioWithOcclusion:
            let commandBuffer = try newCommandBuffer()
            commandBuffers = [commandBuffer]
            // Drawn once a frame, even for a supersampled still: the parts don't move between its points.
            var shadows: ShadowUniforms?
            if effects.lampShadows {
                if shadowMaps == nil {
                    shadowMaps = try ShadowMaps(device: device, queue: commandQueue, library: library)
                }
                // A new turn of the edges' samples each window frame only when the antialiasing
                // averages them; otherwise the edges would shimmer.
                let seed = history != nil && antialiasing ? history!.frameIndex : 0
                shadows = try shadowMaps!.encode(scene, meshes: meshes, seed: seed, strength: effects.shadowStrength,
                                                 commandBuffer: commandBuffer, timing: timing)
            }
            if let history {
                // A window frame.
                let previous = history.previousFrame(size: size, identities: identities, lighting: lighting,
                                                     antialiased: antialiasing, effects: effects)
                light = try sceneTarget(width: width, height: height)
                if antialiasing {
                    // Not on a frame that starts afresh: shown alone, it would sit off the pixels' centers.
                    let jitter = previous != nil ? history.jitter : .zero
                    frame.viewProjection = Self.jittered(unjittered, by: jitter, width: width, height: height)
                    let antialiased = try history.antialiasing(width: width, height: height, device: device)
                    let motion = MotionUniforms(viewProjection: unjittered,
                                                previousViewProjection: previous?.viewProjection ?? unjittered,
                                                previousModel: matrix_identity_float4x4,
                                                targetSize: SIMD2(Float(width), Float(height)))
                    try encodeStudioLight(scene, lighting: lighting, frame: frame, shadows: shadows,
                                          depth: pass.depthAttachment.texture, into: light,
                                          motion: (motion, previous?.transforms ?? transforms,
                                                   antialiased.motion, antialiased.depths),
                                          commandBuffer: commandBuffer, timing: timing)
                    try antialiased.encode(light: light, motion: antialiased.motion, depths: antialiased.depths,
                                           reset: previous == nil, pipeline: resolvePipeline, into: commandBuffer,
                                           timing: timing)
                    light = antialiased.output
                    carriesBackground = true
                    depths = antialiased.depths
                } else {
                    let images = try depthImages()
                    try encodeStudioLight(scene, lighting: lighting, frame: frame, shadows: shadows,
                                          depth: pass.depthAttachment.texture, into: light,
                                          motion: images.map { (still, transforms, $0.motion, $0.depths) },
                                          commandBuffer: commandBuffer, timing: timing)
                    depths = images?.depths
                }
                history.record(viewProjection: unjittered, transforms: transforms, meshes: meshIndices,
                               materials: scene.items.map(\.material), lightTurn: scene.lightTurn,
                               identities: identities,
                               size: size, lighting: lighting, antialiased: antialiasing, effects: effects)
            } else if antialiasing {
                // A still, supersampled: each pass into the scene target, added into the sum.
                let sum = try stillSum(width: width, height: height)
                let points = Supersampling.stillPoints
                for point in 0..<points {
                    frame.viewProjection = Self.jittered(unjittered, by: Supersampling.offset(point, of: points),
                                                         width: width, height: height)
                    let sample = try sceneTarget(width: width, height: height)
                    // The last pass draws the depths for depth of field, if asked.
                    let images = point == points - 1 ? try depthImages() : nil
                    // Each point turns the shadows' sample spiral differently, so their average is smooth.
                    shadows?.seed = UInt32(point)
                    try encodeStudioLight(scene, lighting: lighting, frame: frame, shadows: shadows,
                                          depth: pass.depthAttachment.texture, into: sample,
                                          motion: images.map { (still, transforms, $0.motion, $0.depths) },
                                          commandBuffer: commandBuffer)
                    if let images { depths = images.depths }
                    try encodeStillSample(sample, into: sum, first: point == 0, weight: 1 / Float(points),
                                          commandBuffer: commandBuffer)
                }
                light = sum
                carriesBackground = true
            } else {
                light = try sceneTarget(width: width, height: height)
                let images = try depthImages()
                try encodeStudioLight(scene, lighting: lighting, frame: frame, shadows: shadows,
                                      depth: pass.depthAttachment.texture, into: light,
                                      motion: images.map { (still, transforms, $0.motion, $0.depths) },
                                      commandBuffer: commandBuffer)
                depths = images?.depths
            }
        case .rayTraced(let samplesPerPixel):
            history?.forget()
            if rayTracing == nil { rayTracing = try RayTracedLighting(device: device, library: library) }
            let request = RayTracedLighting.Request(
                samplesPerPixel: samplesPerPixel, backgroundLight: antialiasing ? Self.backgroundLight : nil,
                supersampled: antialiasing, effects: effects, viewProjection: unjittered, previousViewProjection: unjittered,
                previousTransforms: transforms)
            let targets: RayTracedLighting.Targets
            (targets, commandBuffers, badPaths) = try rayTracing!.encode(
                scene, meshes: meshes, environment: environment, frame: frame, depth: pass.depthAttachment.texture,
                width: width, height: height, request: request,
                queue: commandQueue, depthState: depthState)
            light = targets.light
            carriesBackground = antialiasing
            depths = targets.depths
        case .live(let denoiser):
            if rayTracing == nil { rayTracing = try RayTracedLighting(device: device, library: library) }
            let history = history ?? FrameHistory()
            history.startAfreshIfAFrameFailed()
            // Traced smaller and enlarged by MetalFX (step 14a), or at the target's size. While a
            // window's new scaler is being made, at the size its last one takes, or full size.
            let scaler = denoiser == .accumulation && liveScale < 1
                ? try history.scaler(input: Self.tracedSize(width: width, height: height, scale: liveScale),
                                     output: size, device: device) : nil
            let scaled = scaler != nil
            let traced = scaler.map { SIMD2($0.inputWidth, $0.inputHeight) } ?? size
            // Keyed by the traced size, so a new scale starts the history afresh.
            let previous = history.previousFrame(size: traced, identities: identities, lighting: lighting,
                                                 antialiased: antialiasing, effects: effects)
            // Nil while the window is being resized (`FrameHistory.metalFX`): shown undenoised.
            let metalFX = denoiser == .metalFX
                ? try history.metalFX(width: width, height: height, device: device) : nil
            // Antialiased after the accumulation. MetalFX smooths edges itself, and None shows the
            // raw grain, a debugging aid the antialiasing would average away.
            let temporal = antialiasing && denoiser == .accumulation && !scaled
            // Jittered for MetalFX or the antialiasing, which turn the moving samples into smooth
            // edges; shown without either, the jitter would make every edge shimmer. Not on a
            // frame that starts afresh: shown alone, it would sit off the pixels' centers.
            // (In traced pixels; a scaled frame is jittered for MetalFX's scaler, which needs it to
            // rebuild detail, unless antialiasing is off.)
            let jitter = previous != nil && (metalFX != nil || temporal || (scaled && antialiasing))
                ? history.jitter : .zero
            frame.viewProjection = Self.jittered(unjittered, by: jitter, width: traced.x, height: traced.y)
            let samples = max(liveSamplesPerPixel, 1)
            let request = RayTracedLighting.Request(
                samplesPerPixel: samples,
                sequenceOffset: history.nextSequenceOffset(samples: samples), live: true,
                backgroundLight: metalFX != nil ? Self.backgroundLight : nil,
                writesStudioLight: denoiser == .accumulation, effects: effects, viewProjection: unjittered,
                previousViewProjection: previous?.viewProjection ?? unjittered,
                previousTransforms: previous?.transforms ?? transforms,
                moving: denoiser == .accumulation
                    ? SweptCylinder.moving(scene.items, meshes: meshes, previousTransforms: previous?.transforms,
                                           previousMeshes: previous?.meshes) : [],
                timing: timing)
            let targets: RayTracedLighting.Targets
            (targets, commandBuffers, badPaths) = try rayTracing!.encode(
                scene, meshes: meshes, environment: environment, frame: frame, depth: pass.depthAttachment.texture,
                width: traced.x, height: traced.y, request: request,
                queue: commandQueue, depthState: depthState)
            depths = targets.depths
            if denoiser == .accumulation {
                let accumulation = try history.accumulation(width: traced.x, height: traced.y, device: device)
                // The view turning or moving shifts every reflection, a new material (Movement →
                // Finishes) changes what parts reflect and how, and the studio turning (the moving
                // light, step 15) moves every shadow and reflection, so each keeps the history short.
                let sceneChanged = previous.map {
                    $0.viewProjection != unjittered || $0.materials != scene.items.map(\.material)
                        || $0.lightTurn != scene.lightTurn
                } ?? true
                try accumulation.encode(targets, reset: previous == nil, sceneChanged: sceneChanged,
                                        averagesLong: history.averagesLong,
                                        background: scaled ? Self.backgroundLight : nil,
                                        pipeline: rayTracing!.accumulatePipeline,
                                        into: commandBuffers.last!, timing: timing)
                light = accumulation.light
                if let scaler {
                    scaler.encode(light: light, targets: targets, jitter: jitter, resetHistory: previous == nil,
                                  into: commandBuffers.last!)
                    light = scaler.output
                    carriesBackground = true
                    if fNumber != nil {
                        if depthOfField == nil { depthOfField = try DepthOfField(device: device, library: library) }
                        depths = try depthOfField!.enlarged(targets.depths, width: width, height: height,
                                                            into: commandBuffers.last!, timing: timing)
                    }
                }
            } else if let metalFX {
                metalFX.encode(targets, jitter: jitter, view: view, projection: projection,
                               resetHistory: previous == nil, into: commandBuffers.last!)
                light = metalFX.output
                carriesBackground = true
            } else {
                light = targets.liveLight
            }
            if temporal {
                let antialiased = try history.antialiasing(width: width, height: height, device: device)
                try antialiased.encode(light: light, motion: targets.motion, depths: targets.depths,
                                       reset: previous == nil, pipeline: resolvePipeline, into: commandBuffers.last!,
                                       timing: timing)
                light = antialiased.output
                carriesBackground = true
            }
            history.record(viewProjection: unjittered, transforms: transforms, meshes: meshIndices,
                               materials: scene.items.map(\.material), lightTurn: scene.lightTurn,
                               identities: identities,
                           size: traced, lighting: lighting, antialiased: antialiasing, effects: effects)
        }

        let commandBuffer = commandBuffers.last!
        // After the antialiasing, so its history stays sharp and the blur needn't follow motion.
        var blur: DepthOfField.Blur?
        if let fNumber, let depths {
            if depthOfField == nil { depthOfField = try DepthOfField(device: device, library: library) }
            blur = try depthOfField!.encode(light: light, depths: depths, camera: scene.camera, fNumber: fNumber,
                                            carriesBackground: carriesBackground, into: commandBuffer, timing: timing)
        }
        let screenPass = MTLRenderPassDescriptor()
        screenPass.colorAttachments[0].texture = target
        screenPass.colorAttachments[0].loadAction = .dontCare  // every pixel is written
        screenPass.colorAttachments[0].storeAction = .store
        guard let toneEncoder = commandBuffer.makeRenderCommandEncoder(.toneMapping, descriptor: screenPass,
                                                                       timing: timing) else {
            throw RendererError.setupFailed("tone-mapping encoder")
        }
        let clear = Self.backgroundClearColor
        var tone = ToneUniforms(exposure: Self.exposure,
                                background: SIMD3(Float(clear.red), Float(clear.green), Float(clear.blue)),
                                carriesBackground: carriesBackground ? 1 : 0)
        if let blur {
            toneEncoder.setRenderPipelineState(depthOfField!.toneMapPipeline)
            blur.bind(to: toneEncoder)
        } else {
            toneEncoder.setRenderPipelineState(toneMapPipeline)
            toneEncoder.setFragmentTexture(light, index: 0)
        }
        toneEncoder.setFragmentBytes(&tone, length: MemoryLayout<ToneUniforms>.stride, index: 0)
        toneEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        toneEncoder.endEncoding()

        if let captureHandler {
            try encodeCapture(of: target, into: commandBuffer, timing: timing, handler: captureHandler)
        }
        if let drawable {
            if let minimumPresentationInterval {
                commandBuffer.present(drawable, afterMinimumDuration: minimumPresentationInterval)
            } else {
                commandBuffer.present(drawable)
            }
        }
        if case .live = lighting, let failure = history?.gpuFailure {
            // Every buffer's status is final once the last has completed (one queue, in order).
            nonisolated(unsafe) let earlier = Array(commandBuffers.dropLast())
            commandBuffer.addCompletedHandler { last in
                if (earlier + [last]).contains(where: { $0.status == .error }) { failure.record() }
            }
        }
        if let timingHandler {
            // Added before the commit, as Metal requires. One queue runs the buffers in order, so
            // when the last completes the earlier ones (already committed) have finished too, and
            // so have all the frame's timestamp samples.
            // Metal's protocols aren't marked Sendable, but a finished command buffer's times
            // are plain values that no one changes any more, so reading them there is safe. The
            // last buffer comes as the handler's argument: capturing it would make it hold itself.
            nonisolated(unsafe) let earlier = Array(commandBuffers.dropLast())
            nonisolated(unsafe) let timing = timing
            nonisolated(unsafe) let badPaths = badPaths
            let timer = passTimer
            commandBuffer.addCompletedHandler { last in
                let all = earlier + [last]
                let passes = timing.flatMap { timer?.finish($0) } ?? [:]
                let dropped = badPaths.map { Int($0.contents().load(as: UInt32.self)) } ?? 0
                let failure = all.lazy.compactMap(\.error).first.map(GPUFailure.describe)
                timingHandler(FrameTiming(gpuTime: Self.gpuTime(of: all), passes: passes,
                                          failed: all.contains { $0.status == .error }, failure: failure,
                                          badPaths: dropped))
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

    /// The studio-lit picture (step 7a), with ambient occlusion for `.studioWithOcclusion` and
    /// cast shadows with `shadows` (from this frame's `ShadowMaps.encode`), into `light`. With `motion`, the pass also writes motion vectors and depths into the images given
    /// (the window's antialiasing images, or depth of field's), from this frame's unjittered camera and last frame's camera and
    /// transforms (in the items' order).
    private func encodeStudioLight(_ scene: RenderScene, lighting: Lighting, frame: FrameUniforms,
                                   shadows: ShadowUniforms?,
                                   depth: MTLTexture?, into light: MTLTexture,
                                   motion: (uniforms: MotionUniforms, previousTransforms: [simd_float4x4],
                                            motion: MTLTexture, depths: MTLTexture)? = nil,
                                   commandBuffer: MTLCommandBuffer, timing: PassTimestamps? = nil) throws {
        var chosen = motion == nil ? pipeline : motionPipeline
        var occlusionImage: MTLTexture?
        if lighting == .studioWithOcclusion {
            if occlusion == nil { occlusion = try ScreenSpaceOcclusion(device: device, library: library) }
            let occlusion = occlusion!
            try encodeMeshes(scene, frame: frame,
                             pass: try occlusion.distancePass(width: light.width, height: light.height),
                             pipeline: occlusion.distancePipeline, pass: .occlusionDepths,
                             commandBuffer: commandBuffer, timing: timing)
            occlusionImage = try occlusion.encode(camera: scene.camera, viewProjection: frame.viewProjection,
                                                  width: light.width, height: light.height,
                                                  commandBuffer: commandBuffer, timing: timing)
            chosen = motion == nil ? occlusion.occludedPipeline : occlusion.occludedMotionPipeline
        }
        if shadows != nil, let shadowMaps {
            chosen = shadowMaps.studioPipeline(occluded: lighting == .studioWithOcclusion, motion: motion != nil)
        }
        let lightPass = MTLRenderPassDescriptor()
        var attachments = [light]
        if let motion { attachments += [motion.motion, motion.depths] }
        for (i, texture) in attachments.enumerated() {
            lightPass.colorAttachments[i].texture = texture
            lightPass.colorAttachments[i].loadAction = .clear
            lightPass.colorAttachments[i].storeAction = .store
            lightPass.colorAttachments[i].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        }
        lightPass.depthAttachment.texture = depth
        lightPass.depthAttachment.loadAction = .clear
        lightPass.depthAttachment.storeAction = .dontCare
        lightPass.depthAttachment.clearDepth = 1
        try encodeMeshes(scene, frame: frame, pass: lightPass, pipeline: chosen, occlusion: occlusionImage,
                         shadows: shadows, motion: motion.map { ($0.uniforms, $0.previousTransforms) }, pass: .studioLight,
                         commandBuffer: commandBuffer, timing: timing)
    }

    /// Draws every item of `scene` into `pass` with a pipeline whose fragment function takes the
    /// studio-lit shading's inputs, or some of them (`meshFragment`, `meshOccludedFragment`, which
    /// also reads `occlusion`, or `meshDistanceFragment`); with `motion`, a pipeline drawn through
    /// `surfaceVertex` (`meshMotionFragment`, `meshOccludedMotionFragment`); with `shadows`, one of
    /// `ShadowMaps`' pipelines, which also reads the shadow lights' inputs.
    private func encodeMeshes(_ scene: RenderScene, frame: FrameUniforms, pass: MTLRenderPassDescriptor,
                              pipeline: MTLRenderPipelineState, occlusion: MTLTexture? = nil,
                              shadows: ShadowUniforms? = nil,
                              motion: (uniforms: MotionUniforms, previousTransforms: [simd_float4x4])? = nil,
                              pass gpuPass: GPUPass, commandBuffer: MTLCommandBuffer,
                              timing: PassTimestamps? = nil) throws {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(gpuPass, descriptor: pass, timing: timing) else {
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
        if var shadows, let shadowMaps {
            var terms = shadowMaps.irradiance
            encoder.setFragmentBytes(&shadows, length: MemoryLayout<ShadowUniforms>.stride, index: 6)
            encoder.setFragmentBytes(&terms, length: MemoryLayout<SIMD4<Float>>.stride * terms.count, index: 7)
            encoder.setFragmentTexture(shadowMaps.prefiltered, index: 3)
            encoder.setFragmentTexture(shadowMaps.maps, index: 4)
        }
        for (i, item) in scene.items.enumerated() {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, material: item.material)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.setFragmentBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            if let motion {
                var uniforms = motion.uniforms
                uniforms.previousModel = motion.previousTransforms[i]
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<MotionUniforms>.stride, index: 3)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MotionUniforms>.stride, index: 5)
            }
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount,
                                          indexType: .uint32, indexBuffer: mesh.indices,
                                          indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// Adds one pass of a supersampled still into `sum`, as `weight` of it (Antialiasing.metal).
    private func encodeStillSample(_ light: MTLTexture, into sum: MTLTexture, first: Bool, weight: Float,
                                   commandBuffer: MTLCommandBuffer) throws {
        guard let encoder = commandBuffer.makeComputeCommandEncoder() else {
            throw RendererError.setupFailed("supersampling encoder")
        }
        encoder.label = "Still supersampling"
        var uniforms = StillSampleUniforms(first: first ? 1 : 0, weight: weight, background: Self.backgroundLight)
        encoder.setComputePipelineState(stillSamplePipeline)
        encoder.setTexture(light, index: 0)
        encoder.setTexture(sum, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<StillSampleUniforms>.stride, index: 0)
        encoder.dispatchThreads(MTLSize(width: sum.width, height: sum.height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
    }

    /// The color targets of a studio-lit pass that writes motion: light, motion vectors, depths
    /// (`LightWithMotion` in Motion.h).
    static func addMotionTargets(to descriptor: MTLRenderPipelineDescriptor) {
        descriptor.colorAttachments[0].pixelFormat = scenePixelFormat
        descriptor.colorAttachments[1].pixelFormat = TemporalDenoiser.motionFormat
        descriptor.colorAttachments[2].pixelFormat = RayTracedLighting.depthsFormat
        descriptor.depthAttachmentPixelFormat = depthPixelFormat
    }

    /// A supersampled still's sum for a target of this size, made on first use.
    private func stillSum(width: Int, height: Int) throws -> MTLTexture {
        let size = SIMD2(width, height)
        if let texture = stillSums[size] { return texture }
        if stillSums.count >= 4 { stillSums.removeAll() }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw RendererError.setupFailed("supersampling texture")
        }
        stillSums[size] = texture
        return texture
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

    /// The size a ray-traced window frame at `scale` of the target's width and height is traced at:
    /// rounded up, so MetalFX never enlarges by more than it allows (`TemporalScaler.largestScale`).
    public static func tracedSize(width: Int, height: Int, scale: Double) -> SIMD2<Int> {
        let scale = max(scale, 1 / Double(TemporalScaler.largestScale))
        return SIMD2(max(Int((Double(width) * scale).rounded(.up)), 1),
                     max(Int((Double(height) * scale).rounded(.up)), 1))
    }

    /// `projection` (or a whole view-projection) with the image shifted by `jitter` pixels (+x
    /// right, +y down, as MetalFX counts them): a translation in clip space, scaled by w so it is
    /// the same at every depth.
    static func jittered(_ projection: simd_float4x4, by jitter: SIMD2<Float>, width: Int, height: Int) -> simd_float4x4 {
        guard jitter != .zero else { return projection }
        var shift = matrix_identity_float4x4
        shift.columns.3 = SIMD4(2 * jitter.x / Float(width), -2 * jitter.y / Float(height), 0, 1)
        return shift * projection
    }

    /// The light that tone-maps exactly to the background color: the denoiser's output has no
    /// marker for "nothing here", so the background is written into the light itself; the
    /// antialiasing blends it into the edges.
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
    var lightTurn: Float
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
    var carriesBackground: UInt32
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

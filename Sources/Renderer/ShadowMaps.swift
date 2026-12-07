import Metal
import simd

/// Cast shadows without ray tracing (step 13b-1): the studio's softbox and two lamps
/// (`ShadowLights`) each draw the scene's depth into a shadow map every frame (the wheels move),
/// and the studio-lit pass, drawn with this object's pipelines, takes away each light's share
/// where its map shows something in the way, with soft edges as wide as the light. How:
/// CastShadows.h. Lighting → Lamp Shadows with Lighting → Ray Tracing off.
final class ShadowMaps {
    /// Texels across each map. The map spans the scene's bounding sphere, so for the movement
    /// (about 40 mm across) a texel is about 0.02 mm. Three maps of 2048² 32-bit depths take 48 MB.
    static let size = 2048
    /// How much nearer the light than the point a blocker must be, in millimeters.
    static let bias: Float = 0.005

    /// Each light blurred as `StudioEnvironment.prefiltered`, one slice a light.
    let prefiltered: MTLTexture
    /// Each light's nine irradiance terms, one after another.
    let irradiance: [SIMD4<Float>]
    /// The depth maps, one slice a light.
    let maps: MTLTexture
    private let lights: [ShadowLights.Light]
    private let mapPipeline: MTLRenderPipelineState
    private let mapDepthState: MTLDepthStencilState
    /// The studio-lit pipelines with the function constant `castShadows` set, by (occluded, motion).
    private let studioPipelines: [Key: MTLRenderPipelineState]

    private struct Key: Hashable {
        let occluded: Bool
        let motion: Bool
    }

    init(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) throws {
        let image = try StudioEnvironment.studioImage.get()
        lights = try StudioEnvironment.shadowLights.get().lights
        guard lights.count == ShadowLights.count else {
            throw RendererError.setupFailed("shadow lights: the studio has \(lights.count) bright patches, not \(ShadowLights.count)")
        }
        irradiance = lights.flatMap(\.irradiance)

        var pipelines: [Key: MTLRenderPipelineState] = [:]
        for occluded in [false, true] {
            for motion in [false, true] {
                let descriptor = MTLRenderPipelineDescriptor()
                let name = (occluded ? "meshOccluded" : "mesh") + (motion ? "MotionFragment" : "Fragment")
                descriptor.vertexFunction = library.makeFunction(name: motion ? "surfaceVertex" : "meshVertex")
                descriptor.fragmentFunction = try Self.studioFunction(name, castShadows: true, library: library)
                if motion {
                    FrameRenderer.addMotionTargets(to: descriptor)
                } else {
                    descriptor.colorAttachments[0].pixelFormat = FrameRenderer.scenePixelFormat
                    descriptor.depthAttachmentPixelFormat = FrameRenderer.depthPixelFormat
                }
                pipelines[Key(occluded: occluded, motion: motion)] = try device.makeRenderPipelineState(descriptor: descriptor)
            }
        }
        studioPipelines = pipelines

        let map = MTLRenderPipelineDescriptor()
        map.vertexFunction = library.makeFunction(name: "shadowMapVertex")
        map.depthAttachmentPixelFormat = .depth32Float
        map.inputPrimitiveTopology = .triangle  // needed to pick a layer per instance
        mapPipeline = try device.makeRenderPipelineState(descriptor: map)
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        guard let mapDepthState = device.makeDepthStencilState(descriptor: depth) else {
            throw RendererError.setupFailed("shadow map depth state")
        }
        self.mapDepthState = mapDepthState

        let mapsDescriptor = MTLTextureDescriptor()
        mapsDescriptor.textureType = .type2DArray
        mapsDescriptor.pixelFormat = .depth32Float
        mapsDescriptor.width = Self.size
        mapsDescriptor.height = Self.size
        mapsDescriptor.arrayLength = ShadowLights.count
        mapsDescriptor.usage = [.renderTarget, .shaderRead]
        mapsDescriptor.storageMode = .private
        // As `StudioEnvironment.prefiltered`, a slice a light.
        let prefilteredDescriptor = MTLTextureDescriptor()
        prefilteredDescriptor.textureType = .type2DArray
        prefilteredDescriptor.pixelFormat = .rgba16Float
        prefilteredDescriptor.width = StudioEnvironment.prefilteredWidth
        prefilteredDescriptor.height = StudioEnvironment.prefilteredWidth / 2
        prefilteredDescriptor.arrayLength = ShadowLights.count
        prefilteredDescriptor.mipmapLevelCount = StudioEnvironment.prefilteredLevels
        prefilteredDescriptor.usage = [.shaderRead, .shaderWrite]
        prefilteredDescriptor.storageMode = .private
        guard let maps = device.makeTexture(descriptor: mapsDescriptor),
              let prefiltered = device.makeTexture(descriptor: prefilteredDescriptor) else {
            throw RendererError.setupFailed("shadow map textures")
        }
        self.maps = maps
        self.prefiltered = prefiltered
        try StudioEnvironment.prefilter(lights.map(\.pixels), width: image.width, height: image.height,
                                        into: prefiltered, device: device, queue: queue, library: library)
    }

    /// A studio-lit fragment function (`meshFragment`, `meshMotionFragment`, `meshOccludedFragment`,
    /// `meshOccludedMotionFragment`) with its function constant `castShadows` set: Metal refuses
    /// one left unset.
    static func studioFunction(_ name: String, castShadows: Bool, library: MTLLibrary) throws -> MTLFunction {
        let constants = MTLFunctionConstantValues()
        var value = castShadows
        constants.setConstantValue(&value, type: .bool, index: 0)
        return try library.makeFunction(name: name, constantValues: constants)
    }

    /// The studio-lit pipeline that casts shadows, in place of the one without.
    func studioPipeline(occluded: Bool, motion: Bool) -> MTLRenderPipelineState {
        studioPipelines[Key(occluded: occluded, motion: motion)]!
    }

    /// Draws the maps for this frame's scene and returns the uniforms the studio-lit pass reads
    /// them with. Clear parts (rubies) cast no shadow, as with ray tracing's shadow rays.
    /// `seed` turns the edges' sample spiral: a new one each frame or supersample point.
    /// `strength` is `LightingEffects.shadowStrength`.
    func encode(_ scene: RenderScene, meshes: [GPUMesh], seed: UInt32, strength: Float, commandBuffer: MTLCommandBuffer,
                timing: PassTimestamps?) throws -> ShadowUniforms {
        var uniforms = ShadowUniforms(seed: seed, strength: strength, bounds: Self.bounds(of: scene, meshes: meshes),
                                      lights: lights)
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = maps
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1
        pass.renderTargetArrayLength = ShadowLights.count
        guard let encoder = commandBuffer.makeRenderCommandEncoder(.shadowMaps, descriptor: pass, timing: timing) else {
            throw RendererError.setupFailed("shadow map encoder")
        }
        encoder.setRenderPipelineState(mapPipeline)
        encoder.setDepthStencilState(mapDepthState)
        // Only the faces towards the light: the meshes are closed, so a part's far side lies behind
        // its near one. The map turns the world's handedness over (its axes u, v and away from the
        // light, with v down the texture), so those faces come out clockwise. The slope bias keeps
        // a surface the light grazes from shadowing itself; CastShadows.h adds a normal offset.
        encoder.setFrontFacing(.clockwise)
        encoder.setCullMode(.back)
        encoder.setDepthBias(0, slopeScale: 1.5, clamp: 0.01)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<ShadowUniforms>.stride, index: 1)
        for item in scene.items where !item.material.isClear {
            let mesh = meshes[item.mesh.index]
            var draw = DrawUniforms(model: item.transform, material: item.material)
            encoder.setVertexBuffer(mesh.vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&draw, length: MemoryLayout<DrawUniforms>.stride, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                                          indexBuffer: mesh.indices, indexBufferOffset: 0,
                                          instanceCount: ShadowLights.count)
        }
        encoder.endEncoding()
        return uniforms
    }

    /// A sphere round every item, its radius rounded up to a whole millimeter so the maps' scale
    /// doesn't change as parts turn (which would make the shadows' edges shimmer).
    static func bounds(of scene: RenderScene, meshes: [GPUMesh]) -> (center: SIMD3<Float>, radius: Float) {
        let spheres = scene.items.map { item -> (SIMD3<Float>, Float) in
            let mesh = meshes[item.mesh.index]
            let center = item.transform * SIMD4(mesh.boundingCenter, 1)
            return (SIMD3(center.x, center.y, center.z), mesh.boundingRadius)
        }
        guard let first = spheres.first else { return (.zero, 1) }
        var low = first.0 - first.1, high = first.0 + first.1
        for (c, r) in spheres {
            low = simd_min(low, c - r)
            high = simd_max(high, c + r)
        }
        let center = (low + high) / 2
        let radius = spheres.reduce(Float(0)) { max($0, distance($1.0, center) + $1.1) }
        return (center, max(radius.rounded(.up), 1))
    }
}

/// One light's map. Twin of `ShadowLight` in CastShadows.h.
struct ShadowLight {
    var toMap: simd_float4x4
    var direction: SIMD3<Float>
    var spread: SIMD2<Float>
    var texelsPerMM: Float
    var depthPerMM: Float

    /// The map of `light` covering a sphere: looking along the light, its long axis across the
    /// map, the sphere's center moved to the nearest texel so the maps don't shift by part of a
    /// texel from frame to frame.
    init(_ light: ShadowLights.Light, center: SIMD3<Float>, radius: Float) {
        // From the studio's frame to the world: the studio is turned `environmentTurn` about +Y
        // (`inStudio` in MeshShading.h, turned back).
        let turn = FrameRenderer.environmentTurn, c = cos(turn), s = sin(turn)
        func world(_ d: SIMD3<Float>) -> SIMD3<Float> { SIMD3(c * d.x + s * d.z, d.y, -s * d.x + c * d.z) }
        let toLight = world(light.direction), u = world(light.axes.long), v = world(light.axes.short)
        let w = -toLight  // depth grows away from the light
        let span = 2 * radius
        let texel = span / Float(ShadowMaps.size)
        let cu = (dot(center, u) / texel).rounded() * texel, cv = (dot(center, v) / texel).rounded() * texel
        let cw = dot(center, w)
        // Rows: u, v and depth, each from −radius … radius about the center to 0 … 1.
        toMap = simd_float4x4(rows: [
            SIMD4(u / span, 0.5 - cu / span),
            SIMD4(v / span, 0.5 - cv / span),
            SIMD4(w / span, 0.5 - cw / span),
            SIMD4(0, 0, 0, 1),
        ])
        direction = toLight
        spread = light.halfWidths
        texelsPerMM = Float(ShadowMaps.size) / span
        depthPerMM = 1 / span
    }
}

/// Twin of `ShadowUniforms` in CastShadows.h.
struct ShadowUniforms {
    var lights: (ShadowLight, ShadowLight, ShadowLight)
    var seed: UInt32
    var bias: Float
    var strength: Float

    init(seed: UInt32, strength: Float, bounds: (center: SIMD3<Float>, radius: Float), lights: [ShadowLights.Light]) {
        let maps = lights.map { ShadowLight($0, center: bounds.center, radius: bounds.radius) }
        self.lights = (maps[0], maps[1], maps[2])
        self.seed = seed
        bias = ShadowMaps.bias
        self.strength = strength
    }
}

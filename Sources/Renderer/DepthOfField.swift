import Metal
import simd

/// Depth of field (step 7d-2): what is nearer or farther than the focus blurs, as through a
/// camera's lens at `Camera.fNumber`. A post-process on the finished light of any lighting, from
/// the view depth of each pixel: three compute passes make a blurred half-size image, and the
/// tone-mapping pass blends it with the sharp light (`toneMapPipeline`); DepthOfField.metal says
/// how. Its images are kept per target size, like the other passes'.
final class DepthOfField {
    /// The lens is taken to be a full-frame camera's (a 24 mm high sensor) seeing the camera's
    /// field of view at the focus distance: the look of a macro photograph of a movement.
    static let sensorHeight: Float = 24
    /// No disc is larger than this share of the image's height, so the look is the same at any
    /// size; at 4080 × 2422 it is 38 pixels. It must fit in one tile of the gather
    /// (`tileSize` in DepthOfField.metal: 20 half-size pixels, so 40 full-size).
    static let largestRadiusShare: Float = 1 / 64
    static let largestRadiusLimit: Float = 40
    /// The gather's samples per square half-size pixel of its disc (within its 12 to 160): more
    /// is smoother and slower. At 0.5 every blur up to a radius of 10 half-size pixels (20 full) is
    /// sampled this densely.
    static let sampleDensity: Float = 0.5

    private let halvePipeline: MTLComputePipelineState
    private let tilePipeline: MTLComputePipelineState
    private let gatherPipeline: MTLComputePipelineState
    private let enlargePipeline: MTLComputePipelineState
    /// Tone mapping that blends in the blur as it reads each pixel (`toneMapDepthOfFieldFragment`).
    let toneMapPipeline: MTLRenderPipelineState
    private let device: MTLDevice
    private var images: [SIMD2<Int>: Images] = [:]

    struct Images {
        /// Half size: light, and the nearest depth in alpha.
        let halved: MTLTexture
        /// The largest disc in each tile, in full-size pixels.
        let tiles: MTLTexture
        /// Half size: the blurred light.
        let blurred: MTLTexture
        /// For a studio-lit picture with no depths of its own: motion vectors (not used) and depths,
        /// drawn beside the light (`LightWithMotion` in Motion.h). `depths` also holds a scaled
        /// ray-traced frame's depths enlarged (`enlarged`).
        let motion: MTLTexture
        let depths: MTLTexture
    }

    init(device: MTLDevice, library: MTLLibrary) throws {
        func pipeline(_ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else {
                throw RendererError.setupFailed("depth of field function \(name)")
            }
            return try device.makeComputePipelineState(function: function)
        }
        halvePipeline = try pipeline("halveForDepthOfField")
        tilePipeline = try pipeline("findLargestBlur")
        gatherPipeline = try pipeline("gatherDepthOfField")
        enlargePipeline = try pipeline("enlargeDepths")
        let toneMap = MTLRenderPipelineDescriptor()
        toneMap.vertexFunction = library.makeFunction(name: "screenVertex")
        toneMap.fragmentFunction = library.makeFunction(name: "toneMapDepthOfFieldFragment")
        toneMap.colorAttachments[0].pixelFormat = FrameRenderer.colorPixelFormat
        toneMapPipeline = try device.makeRenderPipelineState(descriptor: toneMap)
        self.device = device
    }

    /// The uniforms for `camera` at `fNumber`, for a target `height` pixels high. A thin lens
    /// focused at the target: magnification m = sensor height / the field's height there, focal
    /// length f = distance × m / (1 + m), aperture f / N. A point at depth d spreads into a disc of
    /// radius aperture / 2 × |d − focus| / d at the focus plane, which is scaled into pixels.
    static func uniforms(camera: Camera, fNumber: Float, height: Int, carriesBackground: Bool) -> DepthOfFieldUniforms {
        let focus = simd_length(camera.target - camera.position)
        let fieldHeight = 2 * focus * tan(camera.fieldOfView / 2)
        let magnification = sensorHeight / fieldHeight
        let focalLength = focus * magnification / (1 + magnification)
        let aperture = focalLength / fNumber
        let pixelsPerMillimeter = Float(height) / fieldHeight
        return DepthOfFieldUniforms(
            focusDistance: focus, blurScale: aperture / 2 * pixelsPerMillimeter,
            largestRadius: min(Float(height) * largestRadiusShare, largestRadiusLimit),
            sampleDensity: sampleDensity, carriesBackground: carriesBackground ? 1 : 0,
            background: FrameRenderer.backgroundLight)
    }

    /// What the tone-mapping pass needs to blend in the blur: the images and the uniforms.
    struct Blur {
        let light: MTLTexture
        let depths: MTLTexture
        let images: Images
        var uniforms: DepthOfFieldUniforms

        /// Binds everything `toneMapDepthOfFieldFragment` reads, beside the tone uniforms at
        /// buffer 0.
        func bind(to encoder: MTLRenderCommandEncoder) {
            for (i, texture) in [light, depths, images.halved, images.blurred].enumerated() {
                encoder.setFragmentTexture(texture, index: i)
            }
            var uniforms = uniforms
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<DepthOfFieldUniforms>.stride, index: 1)
        }
    }

    /// Encodes the half-size blur of `light` (alpha 0 where nothing is drawn, unless
    /// `carriesBackground`) by `depths` (view depth in x, 0 where nothing is drawn); returns what
    /// the tone-mapping pass needs to blend it in.
    func encode(light: MTLTexture, depths: MTLTexture, camera: Camera, fNumber: Float, carriesBackground: Bool,
                into commandBuffer: MTLCommandBuffer, timing: PassTimestamps? = nil) throws -> Blur {
        let images = try self.images(width: light.width, height: light.height)
        guard let encoder = commandBuffer.makeComputeCommandEncoder(.depthOfField, timing: timing) else {
            throw RendererError.setupFailed("depth of field encoder")
        }
        var uniforms = Self.uniforms(camera: camera, fNumber: fNumber, height: light.height,
                                     carriesBackground: carriesBackground)
        encoder.setBytes(&uniforms, length: MemoryLayout<DepthOfFieldUniforms>.stride, index: 0)
        func dispatch(_ pipeline: MTLComputePipelineState, _ textures: [MTLTexture], over grid: MTLTexture) {
            encoder.setComputePipelineState(pipeline)
            for (i, texture) in textures.enumerated() { encoder.setTexture(texture, index: i) }
            encoder.dispatchThreads(MTLSize(width: grid.width, height: grid.height, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        }
        dispatch(halvePipeline, [light, depths, images.halved], over: images.halved)
        dispatch(tilePipeline, [images.halved, images.tiles], over: images.tiles)
        dispatch(gatherPipeline, [images.halved, images.tiles, images.blurred], over: images.halved)
        encoder.endEncoding()
        return Blur(light: light, depths: depths, images: images, uniforms: uniforms)
    }

    /// `depths` of a frame traced smaller than the window, enlarged into this size's `depths`
    /// image (step 14a), for `encode`. Timed as part of the depth of field.
    func enlarged(_ depths: MTLTexture, width: Int, height: Int, into commandBuffer: MTLCommandBuffer,
                  timing: PassTimestamps? = nil) throws -> MTLTexture {
        let images = try self.images(width: width, height: height)
        guard let encoder = commandBuffer.makeComputeCommandEncoder(.depthOfField, timing: timing) else {
            throw RendererError.setupFailed("depth enlarging encoder")
        }
        encoder.setComputePipelineState(enlargePipeline)
        encoder.setTexture(depths, index: 0)
        encoder.setTexture(images.depths, index: 1)
        encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
        return images.depths
    }

    /// The images for a target of this size, made on first use; emptied past a few sizes, as a
    /// window being resized leaves old ones behind.
    func images(width: Int, height: Int) throws -> Images {
        let key = SIMD2(width, height)
        if let images = images[key] { return images }
        if images.count >= 4 { images.removeAll() }
        func make(_ format: MTLPixelFormat, _ width: Int, _ height: Int, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(width, 1),
                                                                      height: max(height, 1), mipmapped: false)
            descriptor.usage = usage
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                throw RendererError.setupFailed("depth of field texture")
            }
            return texture
        }
        let halfWidth = (width + 1) / 2, halfHeight = (height + 1) / 2
        let tile = 20  // `tileSize` in DepthOfField.metal
        let readWrite: MTLTextureUsage = [.shaderRead, .shaderWrite]
        let made = Images(
            // Half floats: depths to 0.06 mm at 80 mm, enough to tell in front from behind.
            halved: try make(.rgba16Float, halfWidth, halfHeight, readWrite),
            tiles: try make(.r16Float, (halfWidth + tile - 1) / tile, (halfHeight + tile - 1) / tile, readWrite),
            blurred: try make(.rgba16Float, halfWidth, halfHeight, readWrite),
            motion: try make(TemporalDenoiser.motionFormat, width, height, [.renderTarget, .shaderRead]),
            depths: try make(RayTracedLighting.depthsFormat, width, height, [.renderTarget, .shaderRead, .shaderWrite]))
        images[key] = made
        return made
    }
}

/// Twin of DepthOfFieldUniforms in DepthOfField.h.
struct DepthOfFieldUniforms {
    var focusDistance: Float
    var blurScale: Float
    var largestRadius: Float
    var sampleDensity: Float
    var carriesBackground: UInt32
    var background: SIMD4<Float>
}

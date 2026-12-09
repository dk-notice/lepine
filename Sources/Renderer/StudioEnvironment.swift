import CoreGraphics
import Foundation
import ImageIO
import Metal
import simd

/// The light the movement sits in: a photographed studio ("Studio Small 09" by Sergej Majboroda,
/// Poly Haven, CC0; see ASSETS.md), a 360° image that keeps real light levels, prepared once for
/// image-based lighting (Environment.metal says how):
/// - `prefiltered`: the studio blurred for each roughness, one mip level per step of roughness;
/// - `dfg`: Filament's table of how much a surface reflects for each angle and roughness;
/// - `irradiance`: the diffuse light from every direction, as nine spherical-harmonic terms;
/// - the lamps (`StudioLamps`, step 13a), for the ray tracing's shadow rays: `lampSource`, the
///   lamps alone at full size; `lampPrefiltered`, them blurred as `prefiltered` is, so the rest
///   of the studio is `prefiltered − lampPrefiltered`; `lampTexels` and `lampCumulative`, to pick
///   a lamp pixel by its power.
/// The studio lights the parts but is never drawn as the background.
struct StudioEnvironment {
    static let resourceName = "studio_small_09_2k"
    /// Blur levels from mirror (level 0) to fully rough; level i is roughness i / (count − 1).
    static let prefilteredLevels = 6
    static let prefilteredWidth = 1024
    static let dfgSize = 128
    /// The source's mip level the diffuse light is summed from: 256 × 128 pixels, each the
    /// average of 8 × 8, so no lamp is missed and the sum is quick even in a debug build.
    static let irradianceLevel = 3

    let prefiltered: MTLTexture
    let dfg: MTLTexture
    /// Premultiplied so that the shader's sum is the irradiance divided by π: the light a white
    /// matte surface facing that way gives back (`irradianceTerms`).
    let irradiance: [SIMD4<Float>]
    let lampSource: MTLTexture
    let lampPrefiltered: MTLTexture
    let lampTexels: MTLBuffer
    let lampCumulative: MTLBuffer
    let lampCount: Int
    /// The lamps' luminance times solid angle, summed (`StudioLamps.power`).
    let lampPower: Float

    init(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) throws {
        let image = try Self.studioImage.get()
        // Full floats: the lamps are brighter than half floats would blur well, and converting
        // two million pixels on the CPU is slow; every M3 or later filters 32-bit floats.
        guard device.supports32BitFloatFiltering else {
            throw RendererError.setupFailed("studio light: this GPU can't filter 32-bit float textures")
        }
        let sourceDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: image.width, height: image.height, mipmapped: true)
        sourceDescriptor.usage = .shaderRead
        sourceDescriptor.storageMode = .shared
        let prefilteredDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: Self.prefilteredWidth, height: Self.prefilteredWidth / 2,
            mipmapped: true)
        prefilteredDescriptor.mipmapLevelCount = Self.prefilteredLevels
        prefilteredDescriptor.usage = [.shaderRead, .shaderWrite]
        prefilteredDescriptor.storageMode = .private
        let dfgDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rg16Float, width: Self.dfgSize, height: Self.dfgSize, mipmapped: false)
        dfgDescriptor.usage = [.shaderRead, .shaderWrite]
        dfgDescriptor.storageMode = .private
        let lamps = try Self.studioLamps.get()
        guard let source = device.makeTexture(descriptor: sourceDescriptor),
              let lampSource = device.makeTexture(descriptor: sourceDescriptor),
              let prefiltered = device.makeTexture(descriptor: prefilteredDescriptor),
              let lampPrefiltered = device.makeTexture(descriptor: prefilteredDescriptor),
              let dfg = device.makeTexture(descriptor: dfgDescriptor),
              let lampTexels = Self.buffer(lamps.texels, device: device),
              let lampCumulative = Self.buffer(lamps.cumulative, device: device) else {
            throw RendererError.setupFailed("environment textures")
        }
        for (texture, pixels) in [(source, image.pixels), (lampSource, lamps.pixels)] {
            pixels.withUnsafeBytes { bytes in
                texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0,
                                withBytes: bytes.baseAddress!, bytesPerRow: image.width * 16)
            }
        }
        let smallWidth = image.width >> Self.irradianceLevel, smallHeight = image.height >> Self.irradianceLevel
        guard let small = device.makeBuffer(length: smallWidth * smallHeight * 16, options: .storageModeShared) else {
            throw RendererError.setupFailed("environment buffer")
        }

        guard let prefilterFunction = library.makeFunction(name: "prefilterEnvironment"),
              let dfgFunction = library.makeFunction(name: "integrateDFG"),
              let commandBuffer = queue.makeReportingCommandBuffer(),
              let blit = commandBuffer.makeBlitCommandEncoder() else {
            throw RendererError.setupFailed("environment prefiltering")
        }
        let prefilterPipeline = try device.makeComputePipelineState(function: prefilterFunction)
        let dfgPipeline = try device.makeComputePipelineState(function: dfgFunction)
        blit.generateMipmaps(for: source)
        blit.generateMipmaps(for: lampSource)
        blit.copy(from: source, sourceSlice: 0, sourceLevel: Self.irradianceLevel,
                  sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: smallWidth, height: smallHeight, depth: 1),
                  to: small, destinationOffset: 0, destinationBytesPerRow: smallWidth * 16,
                  destinationBytesPerImage: smallWidth * smallHeight * 16)
        blit.endEncoding()
        guard let compute = commandBuffer.makeComputeCommandEncoder() else {
            throw RendererError.setupFailed("environment prefiltering")
        }
        compute.setComputePipelineState(prefilterPipeline)
        var views: [MTLTexture] = []  // kept alive until the GPU is done
        // The lamps are blurred exactly as the whole studio, so the rest is the difference.
        for (input, output) in [(source, prefiltered), (lampSource, lampPrefiltered)] {
            compute.setTexture(input, index: 0)
            for level in 0..<Self.prefilteredLevels {
                guard let view = output.makeTextureView(
                    pixelFormat: .rgba16Float, textureType: .type2D, levels: level..<(level + 1), slices: 0..<1)
                else { throw RendererError.setupFailed("environment level view") }
                views.append(view)
                var parameters = PrefilterParameters(
                    roughness: Float(level) / Float(Self.prefilteredLevels - 1), sampleCount: 512,
                    sourceTexelSolidAngle: 4 * .pi / Float(image.width * image.height))
                compute.setTexture(view, index: 1)
                compute.setBytes(&parameters, length: MemoryLayout<PrefilterParameters>.stride, index: 0)
                compute.dispatchThreads(MTLSize(width: view.width, height: view.height, depth: 1),
                                        threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            }
        }
        compute.setComputePipelineState(dfgPipeline)
        compute.setTexture(dfg, index: 0)
        var dfgSamples: UInt32 = 1024
        compute.setBytes(&dfgSamples, length: 4, index: 0)
        compute.dispatchThreads(MTLSize(width: Self.dfgSize, height: Self.dfgSize, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        compute.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error {
            throw RendererError.gpuFailed(GPUFailure.describe(error))
        }
        withExtendedLifetime(views) {}

        self.prefiltered = prefiltered
        self.dfg = dfg
        self.lampSource = lampSource
        self.lampPrefiltered = lampPrefiltered
        self.lampTexels = lampTexels
        self.lampCumulative = lampCumulative
        self.lampCount = lamps.texels.count
        self.lampPower = lamps.power
        let smallPixels = Array(UnsafeBufferPointer(
            start: small.contents().bindMemory(to: Float.self, capacity: smallWidth * smallHeight * 4),
            count: smallWidth * smallHeight * 4))
        self.irradiance = Self.irradianceTerms(smallPixels, width: smallWidth, height: smallHeight)
    }

    /// Blurs each of `images` (RGBA floats laid out as the studio image) for every roughness, as
    /// `prefiltered` is made, into its own slice of `target`, a 2D texture array shaped as
    /// `prefiltered`: the shadow lights' shares (`ShadowMaps`, step 13b-1). Waits for the GPU.
    static func prefilter(_ images: [[Float]], width: Int, height: Int, into target: MTLTexture,
                          device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) throws {
        let sourceDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: true)
        sourceDescriptor.usage = .shaderRead
        sourceDescriptor.storageMode = .shared
        guard let function = library.makeFunction(name: "prefilterEnvironment"),
              let commandBuffer = queue.makeReportingCommandBuffer() else {
            throw RendererError.setupFailed("light prefiltering")
        }
        let pipeline = try device.makeComputePipelineState(function: function)
        var kept: [MTLTexture] = []  // alive until the GPU is done
        for (slice, pixels) in images.enumerated() {
            guard let source = device.makeTexture(descriptor: sourceDescriptor),
                  let blit = commandBuffer.makeBlitCommandEncoder() else {
                throw RendererError.setupFailed("light prefiltering")
            }
            pixels.withUnsafeBytes { bytes in
                source.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                               withBytes: bytes.baseAddress!, bytesPerRow: width * 16)
            }
            blit.generateMipmaps(for: source)
            blit.endEncoding()
            guard let compute = commandBuffer.makeComputeCommandEncoder() else {
                throw RendererError.setupFailed("light prefiltering")
            }
            compute.setComputePipelineState(pipeline)
            compute.setTexture(source, index: 0)
            kept.append(source)
            for level in 0..<prefilteredLevels {
                guard let view = target.makeTextureView(pixelFormat: target.pixelFormat, textureType: .type2D,
                                                        levels: level..<(level + 1), slices: slice..<(slice + 1))
                else { throw RendererError.setupFailed("light prefiltering level view") }
                kept.append(view)
                var parameters = PrefilterParameters(
                    roughness: Float(level) / Float(prefilteredLevels - 1), sampleCount: 512,
                    sourceTexelSolidAngle: 4 * .pi / Float(width * height))
                compute.setTexture(view, index: 1)
                compute.setBytes(&parameters, length: MemoryLayout<PrefilterParameters>.stride, index: 0)
                compute.dispatchThreads(MTLSize(width: view.width, height: view.height, depth: 1),
                                        threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            }
            compute.endEncoding()
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error { throw RendererError.gpuFailed(GPUFailure.describe(error)) }
        withExtendedLifetime(kept) {}
    }

    /// The studio image decoded once per process: every renderer (the tests make several)
    /// shares it.
    static let studioImage: Result<StudioImage, Error> = Result { try StudioImage.load() }
    /// A shared buffer holding `values`, at least one element long (Metal refuses an empty one).
    static func buffer<Value>(_ values: [Value], device: MTLDevice) -> MTLBuffer? {
        let length = max(values.count, 1) * MemoryLayout<Value>.stride
        if values.isEmpty { return device.makeBuffer(length: length, options: .storageModeShared) }
        return values.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: length, options: .storageModeShared) }
    }

    /// Its lamps, split off once per process too.
    static let studioLamps: Result<StudioLamps, Error> = Result { StudioLamps(try studioImage.get()) }
    /// The lights that cast shadows without ray tracing (`ShadowLights`, step 13b-1), likewise.
    static let shadowLights: Result<ShadowLights, Error> = Result { ShadowLights(try studioImage.get()) }
}

/// Twin of `PrefilterParameters` in Environment.metal.
struct PrefilterParameters {
    var roughness: Float
    var sampleCount: UInt32
    var sourceTexelSolidAngle: Float
}

/// The studio image as floats, RGBA, linear RGB, top row straight up.
struct StudioImage: Sendable {
    let width: Int
    let height: Int
    let pixels: [Float]

    static func load() throws -> StudioImage {
        guard let url = Bundle.module.url(forResource: StudioEnvironment.resourceName, withExtension: "hdr"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) else {
            throw RendererError.setupFailed("studio image")
        }
        let width = image.width, height = image.height
        // Extended linear sRGB keeps values above 1: the lamps are hundreds of times brighter
        // than the walls. A bitmap context's first row is the image's top.
        var pixels = [Float](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 32,
                bytesPerRow: width * 16, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
                    | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw RendererError.setupFailed("studio image") }
        return StudioImage(width: width, height: height, pixels: pixels)
    }
}

extension StudioEnvironment {

    /// The nine spherical-harmonic terms of the light arriving from each direction, convolved
    /// with the cosine of a matte surface and divided by π (Ramamoorthi and Hanrahan, "An
    /// Efficient Representation for Irradiance Environment Maps", 2001). Each term already holds
    /// its basis constant, so the shader sums
    /// t0 + t1·y + t2·z + t3·x + t4·xy + t5·yz + t6·(3z²−1) + t7·xz + t8·(x²−y²).
    static func irradianceTerms(_ pixels: [Float], width: Int, height: Int) -> [SIMD4<Float>] {
        var sums = [SIMD3<Double>](repeating: .zero, count: 9)
        pixels.withUnsafeBufferPointer { p in
            for row in 0..<height {
                let theta = (Double(row) + 0.5) / Double(height) * .pi
                // Each pixel's share of the sphere: smaller towards the poles.
                let solidAngle = (2 * .pi / Double(width)) * (.pi / Double(height)) * sin(theta)
                for column in 0..<width {
                    let phi = ((Double(column) + 0.5) / Double(width) - 0.5) * 2 * .pi
                    // As directionFromEquirect in EnvironmentMapping.h.
                    let d = SIMD3(sin(theta) * sin(phi), cos(theta), -sin(theta) * cos(phi))
                    let i = (row * width + column) * 4
                    add(SIMD3(Double(p[i]), Double(p[i + 1]), Double(p[i + 2])) * solidAngle, from: d, to: &sums)
                }
            }
        }
        return terms(sums)
    }

    /// The same terms for light arriving from a list of directions (in the studio's frame), each
    /// with its light times solid angle: a shadow light's share (`ShadowLights`).
    static func irradianceTerms(of samples: [(direction: SIMD3<Float>, light: SIMD3<Float>)]) -> [SIMD4<Float>] {
        var sums = [SIMD3<Double>](repeating: .zero, count: 9)
        for s in samples { add(SIMD3<Double>(s.light), from: SIMD3<Double>(s.direction), to: &sums) }
        return terms(sums)
    }

    private static func add(_ light: SIMD3<Double>, from d: SIMD3<Double>, to sums: inout [SIMD3<Double>]) {
        let x = d.x, y = d.y, z = d.z
        sums[0] += light
        sums[1] += light * y
        sums[2] += light * z
        sums[3] += light * x
        sums[4] += light * (x * y)
        sums[5] += light * (y * z)
        sums[6] += light * (3 * z * z - 1)
        sums[7] += light * (x * z)
        sums[8] += light * (x * x - y * y)
    }

    private static func terms(_ sums: [SIMD3<Double>]) -> [SIMD4<Float>] {
        // Basis constants squared (one for projecting, one for evaluating) times the cosine
        // lobe's weight per band (π, 2π/3, π/4), over π.
        let c0 = 0.282095, c1 = 0.488603, c2 = 1.092548, c3 = 0.315392, c4 = 0.546274
        let weights = [c0 * c0, c1 * c1 * 2 / 3, c1 * c1 * 2 / 3, c1 * c1 * 2 / 3,
                       c2 * c2 / 4, c2 * c2 / 4, c3 * c3 / 4, c2 * c2 / 4, c4 * c4 / 4]
        return zip(sums, weights).map { sum, weight in SIMD4<Float>(SIMD3<Float>(sum * weight), 0) }
    }
}

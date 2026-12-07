import Metal
import Testing
@testable import Renderer

/// The temporal accumulation (`Accumulation.metal`) never lets a value that isn't finite into its
/// running mean (step 12-3). One once got in and showed as a green patch that spread and never
/// washed out (`docs/bugs.md` had it as "Green patches in the ray-traced window").
///
/// The kernel is run directly on small hand-made images, a flat surface facing the camera, with
/// not-a-number or infinite values planted where the tracer or the history could have left them.
/// The surface's difference from the studio light is 0.05 everywhere else, so every pixel of the
/// result must come out at studio + 0.05.
@Suite struct AccumulationTests {
    static let size = 16
    static let studio: Float = 0.1
    static let difference: Float = 0.05

    /// A bad sample on a pixel's first frame, when the pixel takes its neighbors' mean: neither it
    /// nor its neighbors may take the bad value in. Without the check, every pixel within 3 of a
    /// bad one came out not-a-number.
    @Test(arguments: [Float.nan, .infinity])
    func aBadSampleOnTheFirstFrameDoesNotSpread(_ bad: Float) throws {
        var run = try Run()
        run.estimate[8 * Self.size + 8] = bad
        let result = try run.accumulate(reset: true)
        #expect(result.allSatisfy { abs($0.light - (Self.studio + Self.difference)) < 1e-5 })
        #expect(result.allSatisfy { $0.frames == 1 })
    }

    /// A bad sample once the pixel has a history: the mean stays what it was, and so does its count
    /// of frames.
    /// Without the check, the bad value entered the mean for good.
    @Test(arguments: [Float.nan, .infinity])
    func aBadSampleLeavesTheMeanAsItWas(_ bad: Float) throws {
        var run = try Run()
        run.estimate[8 * Self.size + 8] = bad
        run.history = .init(repeating: Self.difference, count: Self.size * Self.size)
        run.historyFrames = 10
        let result = try run.accumulate(reset: false)
        #expect(result.allSatisfy { abs($0.light - (Self.studio + Self.difference)) < 1e-5 })
        #expect(result.filter { $0.frames == 10 }.count == 1)  // the bad pixel's
        #expect(result.filter { $0.frames == 11 }.count == Self.size * Self.size - 1)
    }

    /// A bad history pixel (as the green patches had) is gone a frame later: no pixel reads it,
    /// whether it lies under the point's last position (motion 0: the other three taps weigh 0, and
    /// before the check 0 × not-a-number spread it to the pixels left of and above it) or between
    /// it and three others (half a pixel's motion). The bad pixel itself starts again.
    @Test(arguments: [Float(0), 0.5])
    func aBadHistoryPixelIsGoneAFrameLater(_ motion: Float) throws {
        var run = try Run()
        run.history = .init(repeating: Self.difference, count: Self.size * Self.size)
        run.history[8 * Self.size + 8] = .nan
        run.historyFrames = 10
        run.motion = motion
        let result = try run.accumulate(reset: false)
        #expect(result.allSatisfy { abs($0.light - (Self.studio + Self.difference)) < 1e-5 })
        #expect(result.allSatisfy { $0.frames.isFinite })
    }

    /// The kernel's inputs, one value a pixel (gray), and a way to run it once.
    private struct Run {
        let device: MTLDevice
        let pipeline: MTLComputePipelineState
        /// This frame's traced light, the history's mean difference and its frames, the motion
        /// towards last frame's position in pixels (both axes).
        var estimate = [Float](repeating: AccumulationTests.studio + AccumulationTests.difference,
                               count: AccumulationTests.size * AccumulationTests.size)
        var history = [Float](repeating: 0, count: AccumulationTests.size * AccumulationTests.size)
        var historyFrames: Float = 0
        var motion: Float = 0

        init() throws {
            device = try #require(MTLCreateSystemDefaultDevice())
            let library = try device.makeDefaultLibrary(bundle: Bundle.module)
            let function = try #require(library.makeFunction(name: "accumulateLight"))
            pipeline = try device.makeComputePipelineState(function: function)
        }

        /// Runs the kernel once; each pixel's light (red) and frames held, row by row.
        func accumulate(reset: Bool) throws -> [(light: Float, frames: Float)] {
            let n = AccumulationTests.size
            let depth: Float = 50
            func image(_ pixel: (Int) -> SIMD4<Float>) throws -> MTLTexture {
                let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: n,
                                                                          height: n, mipmapped: false)
                descriptor.usage = [.shaderRead, .shaderWrite]
                descriptor.storageMode = .shared
                let texture = try #require(device.makeTexture(descriptor: descriptor))
                let values = (0..<n * n).map(pixel)
                texture.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: values,
                                bytesPerRow: n * MemoryLayout<SIMD4<Float>>.stride)
                return texture
            }
            func gray(_ v: Float, _ a: Float = 1) -> SIMD4<Float> { [v, v, v, a] }
            let textures = [
                try image { gray(estimate[$0]) },                               // estimate
                try image { _ in gray(AccumulationTests.studio) },              // studio
                try image { _ in [motion, motion, 0, 0] },                      // motion
                try image { _ in [depth, depth, 0, 0] },                        // depths: now, last frame
                try image { gray(history[$0], historyFrames) },                 // previous difference
                try image { _ in [depth, 0, 0, 0] },                            // previous depth
                try image { _ in .zero },                                       // difference (out)
                try image { _ in .zero },                                       // depth (out)
                try image { _ in .zero },                                       // light (out)
                try image { _ in [0, 0, 1, 0] },                                // normals
            ]
            var uniforms = AccumulationUniforms(reset: reset ? 1 : 0, maxFrames: TemporalAccumulation.maxFrames,
                                                depthTolerance: TemporalAccumulation.depthTolerance)
            let queue = try #require(device.makeCommandQueue())
            let commands = try #require(queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            for (i, texture) in textures.enumerated() { encoder.setTexture(texture, index: i) }
            encoder.setBytes(&uniforms, length: MemoryLayout<AccumulationUniforms>.stride, index: 0)
            encoder.dispatchThreads(MTLSize(width: n, height: n, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            func read(_ texture: MTLTexture) -> [SIMD4<Float>] {
                var values = [SIMD4<Float>](repeating: .zero, count: n * n)
                texture.getBytes(&values, bytesPerRow: n * MemoryLayout<SIMD4<Float>>.stride,
                                 from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0)
                return values
            }
            return zip(read(textures[8]), read(textures[6])).map { ($0.x, $1.w) }
        }
    }
}

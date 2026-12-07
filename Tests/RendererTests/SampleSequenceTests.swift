import Metal
import Testing
import simd
@testable import Renderer

/// The tracer's first two sample dimensions follow the R2 sequence by path number, and a window's
/// path numbers keep growing (`FrameHistory`'s sequence offset): at 8 paths a pixel and 60 fps
/// they pass 2^20 in about 36 minutes and 2^24 in about 10 hours. Worked out in 32-bit floats,
/// the points fell onto a grid of 16 a side past 2^20 and stood still past 2^24, so the
/// accumulation stopped averaging the grain away (v1.1 code review). 64 consecutive R2 points
/// are always at least 0.079 apart, wrapping round the square.
@Suite struct SampleSequenceTests {
    private static func points(from first: UInt32, count: Int = 64) throws -> [SIMD2<Float>] {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let library = try device.makeDefaultLibrary(bundle: Bundle.module)
        let function = try #require(library.makeFunction(name: "samplePointsForTest"))
        let pipeline = try device.makeComputePipelineState(function: function)
        let buffer = try #require(device.makeBuffer(length: count * MemoryLayout<SIMD2<Float>>.stride,
                                                     options: .storageModeShared))
        let queue = try #require(device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        var first = first
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.setBytes(&first, length: 4, index: 1)
        encoder.dispatchThreads(MTLSize(width: count, height: 1, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: count, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let values = buffer.contents().bindMemory(to: SIMD2<Float>.self, capacity: count)
        return (0..<count).map { values[$0] }
    }

    /// The closest two points, measured round the unit square's wrapped edges.
    private static func closest(_ points: [SIMD2<Float>]) -> Float {
        var nearest = Float.infinity
        for a in points.indices {
            for b in points.indices where b < a {
                let d = abs(points[a] - points[b])
                nearest = min(nearest, simd_length(simd_min(d, 1 - d)))
            }
        }
        return nearest
    }

    @Test(arguments: [UInt32(0), 1 << 20, 1 << 24, 1 << 31, UInt32.max - 63])
    func pointsStaySpreadFarIntoARun(first: UInt32) throws {
        let points = try Self.points(from: first)
        #expect(points.allSatisfy { $0.x >= 0 && $0.x < 1 && $0.y >= 0 && $0.y < 1 })
        #expect(Self.closest(points) > 0.05, "64 points from path \(first)")
    }
}

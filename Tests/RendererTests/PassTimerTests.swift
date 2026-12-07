import Foundation
import Geometry
import Synchronization
import Testing
import simd
@testable import Renderer

/// Each named pass's GPU time from the timestamp counters (step 11b): the passes a frame runs
/// come back, each a plausible time inside the frame's own GPU time.
@Suite struct PassTimerTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)

    /// The timing a frame hands its handler, read after the render has waited for the GPU.
    private func timing(_ lighting: Lighting, fNumber: Float? = nil) throws -> FrameTiming {
        let renderer = try FrameRenderer()
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                             transform: matrix_identity_float4x4,
                             material: .metal(Material.gold, roughness: 0.3))
        var camera = camera
        camera.fNumber = fNumber
        let received = Mutex<FrameTiming?>(nil)
        // Two frames through one history, so the second runs the temporal passes in full.
        let history = FrameHistory()
        for _ in 0..<2 {
            _ = try renderer.renderOffscreen(RenderScene(camera: camera, items: [floor]), width: 256, height: 192,
                                             lighting: lighting, history: history,
                                             timingHandler: { timing in received.withLock { $0 = timing } })
        }
        // The completed handler may run just after the wait returns.
        for _ in 0..<200 where received.withLock({ $0 == nil }) { usleep(5_000) }
        return try #require(received.withLock { $0 })
    }

    @Test func rayTracedFrameTimesEachOfItsPasses() throws {
        let timing = try timing(.live(.accumulation), fNumber: 8)
        #expect(Set(timing.passes.keys) == [.instances, .surfaces, .rayTracing, .accumulation, .antialiasing,
                                            .depthOfField, .toneMapping])
        for (pass, seconds) in timing.passes {
            // Inside the frame: each pass runs within the command buffers' spans.
            #expect(seconds > 0 && seconds <= timing.gpuTime * 1.01, "\(pass): \(seconds) s of \(timing.gpuTime)")
        }
    }

    /// A render pass is timed by its stages, not from the vertex stage's start (which runs ahead
    /// alongside earlier passes) to the fragment stage's end: tone mapping, one triangle reading
    /// one image, takes less than the tracing. Timed start to end it took nearly the whole frame
    /// in the window (6.7 of 6.8 ms, step 11b).
    @Test func aRenderPassIsTimedByItsStages() throws {
        let timing = try timing(.live(.accumulation))
        let toneMapping = try #require(timing.passes[.toneMapping])
        let rayTracing = try #require(timing.passes[.rayTracing])
        #expect(toneMapping < rayTracing, "tone mapping \(toneMapping) s, ray tracing \(rayTracing) s")
    }

    @Test func studioLitFrameTimesItsPasses() throws {
        // Lamp shadows are on by default: the shadow maps are drawn first (step 13b-1).
        #expect(Set(try timing(.studio).passes.keys) == [.shadowMaps, .studioLight, .antialiasing, .toneMapping])
        #expect(Set(try timing(.studioWithOcclusion).passes.keys)
            == [.shadowMaps, .occlusionDepths, .occlusion, .studioLight, .antialiasing, .toneMapping])
    }
}

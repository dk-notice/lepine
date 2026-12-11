import Foundation
import Geometry
import Metal
import Testing
import simd
@testable import Renderer

/// The same input must give the same picture, every time. A supersampled ray-traced still draws
/// the surfaces again at each of its points; committed while the GPU was still tracing the last
/// batch, now and then one batch's rays all found nothing (the still came out 1.8% too light in
/// the shadows) or the GPU hung (`RayTracedLighting.encode`; found 2026-12-07).
@Suite struct RepeatedRenderTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let renders = 1000

    /// `LiveRayTracingTests`' floor under a roof, 1000 times at 256 samples a pixel (16 points of
    /// 16 samples: one batch a point, so the surfaces are drawn again before every batch but the
    /// first): every still the same to the byte as the first, none failed on the GPU. About 13.5 s
    /// (2026-12-11; 9 s when written).
    /// Without the fix it failed in 4 of 4 runs (300 renders caught it in 2 of 3).
    @Test func aRayTracedStillComesOutTheSameEveryTime() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: try Self.floorUnderARoof(renderer, floor: Self.matteWhite))
        func render() throws -> OffscreenImage {
            try renderer.renderOffscreen(scene, width: 128, height: 96, lighting: .rayTraced(samplesPerPixel: 256))
        }
        let first = try render()
        var differing = 0
        var failures: [String] = []
        for _ in 1..<Self.renders {
            do {
                if try render().bgraBytes != first.bgraBytes { differing += 1 }
            } catch {
                failures.append("\(error)")
            }
        }
        // Each kind of failure once, with how often: which pass faulted tells the causes apart.
        let kinds = Dictionary(failures.map { ($0, 1) }, uniquingKeysWith: +)
            .map { "\($0.value) × \($0.key)" }.sorted().joined(separator: " | ")
        #expect(differing == 0, "\(differing) of \(Self.renders - 1) stills differ from the first")
        #expect(failures.isEmpty, "\(failures.count) failed: \(kinds)")
    }

    /// A measurement, not run by default (`docs/testing.md`, "Opt-in tests"): window frames drawn
    /// back to back, up to three in flight as a window draws them, counting the frames that fail
    /// on the GPU. For the window's GPU hangs (`docs/bugs.md`). Set LEPINE_MEASURE_LIVE to run it;
    /// LEPINE_MEASURE_FRAMES (default 5000), LEPINE_MEASURE_WIDTH and _HEIGHT (2560 × 1600)
    /// change it. Measured 2026-12-07: 0 failed in 2 × 5000 frames, about 70 s each.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LEPINE_MEASURE_LIVE"] != nil))
    func windowFramesDontFail() throws {
        func setting(_ name: String, _ fallback: Int) -> Int {
            ProcessInfo.processInfo.environment[name].flatMap(Int.init) ?? fallback
        }
        let frames = setting("LEPINE_MEASURE_FRAMES", 5000)
        let width = setting("LEPINE_MEASURE_WIDTH", 2560), height = setting("LEPINE_MEASURE_HEIGHT", 1600)
        let renderer = try FrameRenderer()
        let gilt = Material.metal(Material.gold, roughness: 0.3)
        let scene = RenderScene(camera: camera, items: try Self.floorUnderARoof(renderer, floor: gilt))
        let history = FrameHistory()
        let inFlight = DispatchSemaphore(value: 3)
        final class Count: @unchecked Sendable {
            let lock = NSLock()
            var finished = 0, failed = 0
        }
        let count = Count()
        func target(_ format: MTLPixelFormat) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                      height: height, mipmapped: false)
            descriptor.usage = .renderTarget
            descriptor.storageMode = .private
            return try #require(renderer.device.makeTexture(descriptor: descriptor))
        }
        let targets = try (0..<3).map { _ in
            (color: try target(FrameRenderer.colorPixelFormat), depth: try target(FrameRenderer.depthPixelFormat))
        }
        let start = Date()
        var committed = 0
        defer {
            // Every frame committed finishes before the semaphore goes: one freed below its
            // start value traps, which would crash the run if a frame threw part-way.
            for _ in 0..<min(committed, 3) { inFlight.wait() }
            for _ in 0..<3 { inFlight.signal() }
        }
        for k in 0..<frames {
            inFlight.wait()
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = targets[k % 3].color
            pass.depthAttachment.texture = targets[k % 3].depth
            try renderer.renderFrame(scene, into: pass, lighting: .live(.accumulation), history: history,
                                     timingHandler: { timing in
                count.lock.lock()
                count.finished += 1
                if timing.failed { count.failed += 1 }
                count.lock.unlock()
                inFlight.signal()
            })
            committed += 1
        }
        for _ in 0..<min(committed, 3) { inFlight.wait() }
        for _ in 0..<min(committed, 3) { inFlight.signal() }
        let report = String(format: "MEASURE window frames: %d of %d at %d × %d failed, %.1f s", count.failed,
                            count.finished, width, height, Date().timeIntervalSince(start))
        print(report)
        #expect(count.failed == 0, "\(report)")
    }

    /// A 40 mm square floor, its top at z = 0, with a matte roof over its +x half at z 3 … 3.5.
    static func floorUnderARoof(_ renderer: FrameRenderer, floor material: Material) throws -> [DrawItem] {
        func raised(_ z: Float) -> simd_float4x4 {
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4(0, 0, z, 1)
            return m
        }
        let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(
            of: Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]]), thickness: 1)),
            transform: raised(-0.5), material: material)
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(
            of: Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]]), thickness: 0.5)),
            transform: raised(3.25), material: matteWhite)
        return [floor, roof]
    }
}

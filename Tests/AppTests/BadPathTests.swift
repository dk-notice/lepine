import Foundation
import Synchronization
import Testing
@testable import LepineApp
import Movement
import Renderer

/// The tracer drops a path that comes out infinite or not-a-number, or would trace a ray that
/// isn't traceable, and counts it (`FrameTiming.badPaths`, step 12-3). Dropping keeps the picture
/// clean, but each dropped path is a fault in the shading: on the whole movement, as the window
/// draws it, none may be dropped.
///
/// Live ray-traced frames of the whole scene (every material: gilt, rhodium, blued steel, ruby,
/// enamel, the finishes) from five views, 1/120 s of watch time apart through a beat, so the
/// escapement and balance move.
@MainActor @Suite(.serialized) struct BadPathTests {
    static let views: [(name: String, camera: OrbitCamera)] = [
        ("back", .back),
        ("dial", .dial),
        ("back-flat", .backFlat),
        ("close-escapement", OrbitCamera(yaw: 0.6, pitch: 0.5, distance: 30)),
        ("grazing", OrbitCamera(yaw: 2.2, pitch: 0.05, distance: 45)),
    ]
    static let frames = 48
    static let size = (width: 640, height: 400)
    static let time = WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30)

    @Test func theMovementDropsNoPaths() throws {
        let renderer = try FrameRenderer()
        let scene = try MovementScene(renderer: renderer)
        let dropped = Mutex<(paths: Int, frames: Int)>((0, 0))
        var perView: [String] = []
        for view in Self.views {
            let before = dropped.withLock { $0.paths }
            let history = FrameHistory()
            for k in 0..<Self.frames {
                let time = WatchTime(secondsSinceMidnight: Self.time.secondsSinceMidnight + Double(k) / 120)
                _ = try renderer.renderOffscreen(
                    scene.scene(at: time, camera: view.camera.camera(), dial: .ring, showsFrame: true, finishes: .all),
                    width: Self.size.width, height: Self.size.height, lighting: .live(.accumulation),
                    history: history, timingHandler: { timing in
                        dropped.withLock { $0.paths += timing.badPaths; $0.frames += 1 }
                    })
            }
            // Metal may call a finished frame's handler just after the wait for it returns.
            let expected = Self.frames * (perView.count + 1)
            let deadline = Date().addingTimeInterval(2)
            while dropped.withLock({ $0.frames }) < expected && Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
            perView.append("\(view.name) \(dropped.withLock { $0.paths } - before)")
        }
        let total = dropped.withLock { $0 }
        #expect(total.frames == Self.frames * Self.views.count, "not every frame's count came back")
        #expect(total.paths == 0, "paths dropped: \(perView.joined(separator: ", "))")
    }
}

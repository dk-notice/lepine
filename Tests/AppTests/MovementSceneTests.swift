import Movement
import Renderer
import Testing
import simd
@testable import LepineApp

/// What the scene draws, against what Movement says (step 12-1): `MovementScene` places parts
/// itself, in single precision so the pictures stay as they were, so it could drift from
/// `Calibre.transform` unseen; and each item's identity must stay with its part, or a window's
/// history (`FrameHistory`) matches the wrong things.
@MainActor @Suite struct MovementSceneTests {
    static let shared = Result {
        let renderer = try FrameRenderer()
        return try MovementScene(renderer: renderer)
    }

    static let camera = Camera(position: [0, 0, 100], target: [0, 0, 0], fieldOfView: 0.5, near: 1, far: 1000)

    /// Moments to check: a whole second, and one inside a beat's motion (each beat's motion takes
    /// the 8.3 ms before it), when the escape wheel and fork are between their resting angles.
    nonisolated static let times = [WatchTime(secondsSinceMidnight: 10 * 3600 + 8 * 60 + 30),
                        WatchTime(secondsSinceMidnight: 3 * 3600 + 41 * 60 + 7 + 1.0 / 6 - 0.004)]

    private static func float(_ m: simd_double4x4) -> simd_float4x4 {
        simd_float4x4(SIMD4<Float>(m.columns.0), SIMD4<Float>(m.columns.1), SIMD4<Float>(m.columns.2),
                      SIMD4<Float>(m.columns.3))
    }

    /// The largest difference between two transforms' entries (millimeters for the translation).
    private static func distance(_ a: simd_float4x4, _ b: simd_float4x4) -> Float {
        (0..<4).map { abs(a[$0] - b[$0]).max() }.max()!
    }

    /// Within 1e-4: the escape arbor's angle comes from Movement unreduced (about −1281 radians,
    /// which the escape wheel's mounting angle of about +1281.8 cancels), and the scene turns it in
    /// single precision, so the escape pinion and arbor are up to 6e-5 radians off (measured 4e-5,
    /// step 12-1): 0.03 µm at the pinion's rim. Every other part matched within 1e-5. A wrong
    /// frame or offset would be off by far more.
    static let tolerance: Float = 1e-4

    /// Window ray tracing takes each moving part to stay in the cylinder round its own Z axis
    /// that holds its mesh (`SweptCylinder`, step 14b-2): every item whose transform changes must
    /// only turn about that axis, its Z axis and origin staying put. Checked from each moment to
    /// one 1/120 s later (inside or across a beat's motion) and to 0.3 s later (a beat on). The
    /// hairspring's frame stays and its mesh is swapped, which the renderer counts as moving.
    @Test(arguments: times)
    func movingPartsOnlyTurnAboutTheirOwnAxes(_ time: WatchTime) throws {
        let scene = try Self.shared.get()
        let before = scene.scene(at: time, camera: Self.camera, dial: .ring, showsFrame: true, finishes: .all).items
        for later in [1.0 / 120, 0.3] {
            let after = scene.scene(at: WatchTime(secondsSinceMidnight: time.secondsSinceMidnight + later),
                                    camera: Self.camera, dial: .ring, showsFrame: true, finishes: .all).items
            try #require(after.count == before.count)
            for (index, (a, b)) in zip(before, after).enumerated() where a.transform != b.transform {
                let axisMoved = length(a.transform.columns.2 - b.transform.columns.2)
                let originMoved = length(a.transform.columns.3 - b.transform.columns.3)
                #expect(axisMoved < 1e-5 && originMoved < 1e-4, "item \(index): axis \(axisMoved), origin \(originMoved) mm")
            }
        }
    }

    @Test(arguments: times)
    func everyPartIsDrawnWhereTheCalibrePlacesIt(_ time: WatchTime) throws {
        let scene = try Self.shared.get()
        let calibre = scene.calibre
        let pose = calibre.pose(at: time)
        let items = scene.scene(at: time, camera: Self.camera, dial: .ring, showsFrame: true, finishes: .all).items
        // The scene's order: moving parts, hairspring, dial and printing, frame parts.
        let spring = calibre.hairspring
        var expected = calibre.parts.map { calibre.transform(of: $0, in: pose) }
        expected.append(calibre.transform(of: calibre.hairspringFrame, in: pose,
                                          offset: [0, 0, (spring.bottom + spring.top) / 2]))
        expected.append(calibre.transform(of: calibre.dialFrame, in: pose, offset: [0, 0, (Dial.back + Dial.front) / 2]))
        expected.append(calibre.transform(of: calibre.dialFrame, in: pose,
                                          offset: [0, 0, (Dial.front + Dial.printingFront) / 2]))
        expected += calibre.frameParts.map { _ in calibre.transform(of: calibre.placements[0].name, in: pose) }
        try #require(items.count == expected.count)
        for (index, (item, transform)) in zip(items, expected).enumerated() {
            let off = Self.distance(item.transform, Self.float(transform))
            #expect(off < Self.tolerance, "item \(index): \(off)")
        }
    }

    /// Each item's identity is unique, and a part keeps it when other parts are hidden or the
    /// hairspring changes shape, so only a real change of the list restarts a window's history.
    @Test func eachPartKeepsItsOwnIdentity() throws {
        let scene = try Self.shared.get()
        func identities(_ time: WatchTime, dial: Dial.Style, frame: Bool) -> [Int] {
            scene.scene(at: time, camera: Self.camera, dial: dial, showsFrame: frame, finishes: .all).items.map(\.identity)
        }
        let all = identities(Self.times[0], dial: .ring, frame: true)
        #expect(Set(all).count == all.count)
        // A moment with the balance elsewhere, so the hairspring is another of its shapes.
        func hairspringMesh(_ time: WatchTime) -> MeshHandle {
            scene.scene(at: time, camera: Self.camera, dial: .ring, showsFrame: true, finishes: .all)
                .items[scene.calibre.parts.count].mesh
        }
        #expect(hairspringMesh(Self.times[1]) != hairspringMesh(Self.times[0]))
        #expect(identities(Self.times[1], dial: .ring, frame: true) == all)
        // Hiding the dial or the frame drops their items and leaves every other number as it was.
        let n = scene.calibre.parts.count
        let dialIdentities = [all[n + 1], all[n + 2]]
        #expect(identities(Self.times[0], dial: .none, frame: true) == all.filter { !dialIdentities.contains($0) })
        #expect(identities(Self.times[0], dial: .ring, frame: false) == Array(all.prefix(n + 3)))
    }
}

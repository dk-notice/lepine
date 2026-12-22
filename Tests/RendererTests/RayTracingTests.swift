import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// The ray-traced lighting (step 7b-1): parts shadow the studio and reflect each other, and
/// where nothing is in the way it gives the same light as the studio alone.
///
/// Each scene is a floor seen straight down from 2 mm above it, with other parts placed
/// outside the camera's view, so every pixel is floor and only the lighting differs between
/// the two renders compared.
@Suite struct RayTracingTests {
    /// Looking straight down at the floor from 2 mm; 90° vertical field, so the image's rows
    /// span the floor from y = -2 (bottom) to y = 2 (top).
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 128, height: 96)
    static let lighting = Lighting.rayTraced(samplesPerPixel: 64)

    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let mirror = Material.metal(Material.steel, roughness: 0.05)
    /// Machined finishes (step 7c-1): the tracing works out the grooves from the G-buffer, the
    /// studio light from the part's own frame, and the two must agree.
    static let finished = [
        Material.metal(Material.rhodium, roughness: 0.28).finished(.cotesDeGeneve, anisotropy: 0.7),
        Material.metal(Material.rhodium, roughness: 0.45).finished(.perlage, anisotropy: 0.6),
        Material.metal(Material.gold, roughness: 0.3).finished(.circularGraining(center: [0.5, -0.3]), anisotropy: 0.6),
    ]
    /// Blued steel (step 7c-2): the tracing reads the film from the G-buffer and the parts it
    /// hits, the studio light from the draw; the two must agree. As polished as `mirror`.
    static let blued = Material.bluedSteel(roughness: 0.05)
    /// Plain steel at the screws' roughness: straight down, one of the studio's lamp edges lies
    /// in its blurred reflection, where a small difference in roughness shows most.
    static let screwSteel = Material.metal(Material.steel, roughness: 0.15)

    /// With nothing but the floor, no ray finds anything: the ray-traced image must be the
    /// studio-lit one. Fails if the two shaders' materials or light drift apart.
    @Test(arguments: [matteWhite, mirror, blued, screwSteel] + finished)
    func rayTracedLightMatchesTheStudioWhereNothingIsInTheWay(_ floor: Material) throws {
        let renderer = try FrameRenderer()
        let items = [try floorItem(floor, renderer)]
        let studio = try render(items, .studio, renderer)
        let traced = try render(items, Self.lighting, renderer)
        let largest = zip(studio.bgraBytes, traced.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(largest <= 2, "\(largest) levels apart")
    }

    /// The same for the finished floors seen from 45° above, where a finish's grooves turn the
    /// reflection most: looking straight down, Côtes de Genève barely changes it, so the test
    /// above would miss the tracing losing its grooves.
    @Test(arguments: finished + [blued])
    func finishedFloorsMatchTheStudioFromAnAngle(_ floor: Material) throws {
        let renderer = try FrameRenderer()
        let oblique = Camera(position: [0, -3, 3], target: [0, 0, 0], fieldOfView: 0.8, near: 0.1, far: 100)
        let scene = RenderScene(camera: oblique, items: [try floorItem(floor, renderer)])
        let studio = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height, lighting: .studio)
        let traced = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                  lighting: Self.lighting)
        let largest = zip(studio.bgraBytes, traced.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(largest <= 2)
    }

    /// A roof 3 mm up over the right half (x > 0), above the camera so it isn't seen, hides most
    /// of the studio from the floor beneath it: ray-traced, that half goes much darker than the
    /// other, which loses only the part of the sky the roof's edge hides from it. Each half is
    /// measured against its own studio-lit brightness.
    @Test func aRoofShadowsTheFloorBeneathIt() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floorItem(Self.matteWhite, renderer), roof]
        let studio = try render(items, .studio, renderer)
        let traced = try render(items, Self.lighting, renderer)
        // Columns well inside each half, away from the roof's edge above x = 0.
        let open = brightness(traced, columns: 4..<40) / brightness(studio, columns: 4..<40)
        let covered = brightness(traced, columns: 88..<124) / brightness(studio, columns: 88..<124)
        #expect(covered < 0.6 * open)
    }

    /// A red block standing beyond the top of the view shows in a polished floor: ray-traced,
    /// the image's top rows turn red; lit by the studio alone, the floor reflects no neighbor.
    @Test func aPolishedFloorReflectsAPartBesideIt() throws {
        let renderer = try FrameRenderer()
        let blockOutline = Outline(outer: [[-20, 2.5], [20, 2.5], [20, 4], [-20, 4]])
        let block = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: blockOutline, thickness: 6)),
                             transform: translation(0, 0, 3),
                             material: .dielectric([0.8, 0.02, 0.02], roughness: 0.5))
        let items = [try floorItem(Self.mirror, renderer), block]
        let studio = try render(items, .studio, renderer)
        let traced = try render(items, Self.lighting, renderer)
        func redOverBlue(_ image: OffscreenImage) -> Float {
            let mean = meanColor(image, rows: 0..<24, columns: 0..<Self.size.width)
            return mean.x / mean.z
        }
        #expect(redOverBlue(traced) > 1.5 * redOverBlue(studio))
    }

    /// A fresh renderer with no meshes still renders an empty scene ray-traced, all background:
    /// there is nothing to build an acceleration structure from.
    @Test func anEmptySceneRayTracedIsAllBackground() throws {
        let image = try FrameRenderer().renderOffscreen(RenderScene(camera: camera, items: []),
                                                        width: 16, height: 12, lighting: Self.lighting)
        let background = FrameRenderer.backgroundSRGB
        for y in 0..<12 {
            for x in 0..<16 {
                let p = image.pixel(x: x, y: y)
                #expect(p.red == background.red && p.green == background.green && p.blue == background.blue)
            }
        }
    }

    /// A still of more samples than a command queue's 64 waiting command buffers can hold in
    /// 16-sample batches (2000 samples over 16 points: 128 batches) finishes. It once hung forever: every batch
    /// was made before any was committed, and the 65th waited for a free slot that never came.
    /// The render runs on its own thread so a hang fails this test after a minute instead of
    /// stopping the whole run (the stuck thread is left behind).
    @Test func aStillOfMoreThan64BatchesFinishes() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [try floorItem(Self.matteWhite, renderer)])
        let finished = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var outcome: Result<OffscreenImage, Error>?
        nonisolated(unsafe) let unsafeRenderer = renderer
        nonisolated(unsafe) let unsafeScene = scene
        Thread {
            outcome = Result { try unsafeRenderer.renderOffscreen(unsafeScene, width: 16, height: 12,
                                                                  lighting: .rayTraced(samplesPerPixel: 2000)) }
            finished.signal()
        }.start()
        let timedOut = finished.wait(timeout: .now() + 60) == .timedOut
        #expect(!timedOut, "a 2000-sample still did not finish within a minute")
        if !timedOut { _ = try #require(outcome).get() }
    }

    // MARK: - Scenes and measurements

    /// A 40 mm square floor, its top face at z = 0.
    private func floorItem(_ material: Material, _ renderer: FrameRenderer) throws -> DrawItem {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                        transform: translation(0, 0, -0.5), material: material)
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }

    private func render(_ items: [DrawItem], _ lighting: Lighting, _ renderer: FrameRenderer) throws -> OffscreenImage {
        try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                     width: Self.size.width, height: Self.size.height, lighting: lighting)
    }

    /// Mean linear color over a block of pixels.
    private func meanColor(_ image: OffscreenImage, rows: Range<Int>, columns: Range<Int>) -> SIMD3<Float> {
        var sum = SIMD3<Float>.zero
        for y in rows {
            for x in columns {
                let p = image.pixel(x: x, y: y)
                sum += Material.linear(fromSRGB: SIMD3(Float(p.red), Float(p.green), Float(p.blue)) / 255)
            }
        }
        return sum / Float(rows.count * columns.count)
    }

    /// Mean linear brightness of whole columns, top to bottom.
    private func brightness(_ image: OffscreenImage, columns: Range<Int>) -> Float {
        simd_dot(meanColor(image, rows: 0..<Self.size.height, columns: columns), [0.2126, 0.7152, 0.0722])
    }
}

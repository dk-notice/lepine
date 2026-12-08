import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// The moving light (step 15): the studio turned about +Z, the movement's axis
/// (`RenderScene.lightTurn`). Every lighting reads the studio through one turn (`inStudio` in
/// MeshShading.h, `StudioTurn` for the shadow maps), so turning the scene, the camera and the
/// studio together by the same angle must give the same picture: a lighting that forgot the turn
/// (a lamp's aimed rays, a shadow map's light) would leave its shadows or highlights behind.
///
/// The scene: a post 0.6 mm tall off the center of a floor, seen straight down from the back
/// (2 mm away, as in `ShadowMapTests`), the floor polished so the studio's reflections show.
@Suite struct MovingLightTests {
    static let size = (width: 128, height: 96)
    static let floorMaterial = Material.metal(Material.steel, roughness: 0.3)
    static let postMaterial = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let turn: Float = 2.0

    static let lightings: [Lighting] = [.studio, .studioWithOcclusion, .rayTraced(samplesPerPixel: 256)]

    /// Turned together, the picture stays the same. Drawn without ray tracing: at most 2 levels
    /// apart in any pixel (float rounding in the turned transforms). Ray-traced, each pixel's
    /// random reflection rays are laid out round axes fixed in the world (`frameAround`), so
    /// turning the scene changes its grain but not what it averages to: there the means of
    /// 8 × 8-pixel blocks are compared, at most 1 level apart, at 256 samples a pixel. Measured
    /// (step 15): 1 level apart drawn, 0.22 ray-traced; turned alone, about 43 on average.
    @Test(arguments: lightings)
    func turningEverythingTogetherChangesNothing(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        let scene = try postScene(renderer)
        let rotation = simd_float4x4(simd_quatf(angle: Self.turn, axis: [0, 0, 1]))
        var turned = scene
        turned.items = scene.items.map { var item = $0; item.transform = rotation * $0.transform; return item }
        turned.camera.up = simd_act(simd_quatf(angle: Self.turn, axis: [0, 0, 1]), scene.camera.up)
        turned.lightTurn = Self.turn
        let before = try render(scene, lighting, renderer)
        let after = try render(turned, lighting, renderer)
        if case .rayTraced = lighting {
            let blocks = largestBlockDifference(before, after)
            #expect(blocks <= 1, "\(lighting): blocks \(blocks) apart")
        } else {
            let largest = largestDifference(before, after)
            #expect(largest <= 2, "\(lighting): \(largest) levels apart")
        }
    }

    /// The turn does something: the studio turned alone, the scene and camera left as they
    /// were, moves the reflections and the post's shadows, several levels on average.
    @Test(arguments: lightings)
    func turningTheStudioAloneMovesTheLight(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        let scene = try postScene(renderer)
        var turned = scene
        turned.lightTurn = Self.turn
        let before = try render(scene, lighting, renderer)
        let after = try render(turned, lighting, renderer)
        let mean = meanDifference(before, after)
        #expect(mean > 3, "\(lighting): \(mean) levels apart on average")
    }

    // MARK: - Scenes and measurements

    private func postScene(_ renderer: FrameRenderer) throws -> RenderScene {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                             transform: translation(0, 0, -0.5), material: Self.floorMaterial)
        let outline = Outline(outer: [[-0.1, -0.1], [0.1, -0.1], [0.1, 0.1], [-0.1, 0.1]])
        let post = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: outline, thickness: 0.6)),
                            transform: translation(0.3, 0.2, 0.3), material: Self.postMaterial)
        let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
        return RenderScene(camera: camera, items: [floor, post])
    }

    private func render(_ scene: RenderScene, _ lighting: Lighting, _ renderer: FrameRenderer) throws -> OffscreenImage {
        try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height, lighting: lighting)
    }

    private func largestDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Int {
        zip(a.bgraBytes, b.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }

    /// The largest difference, per channel in 8-bit levels, between the means of the two
    /// images' 8 × 8-pixel blocks.
    private func largestBlockDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Double {
        var largest = 0.0
        for by in stride(from: 0, to: a.height, by: 8) {
            for bx in stride(from: 0, to: a.width, by: 8) {
                for c in 0..<3 {
                    var sum = 0
                    for y in by..<min(by + 8, a.height) {
                        for x in bx..<min(bx + 8, a.width) {
                            let i = (y * a.width + x) * 4 + c
                            sum += Int(a.bgraBytes[i]) - Int(b.bgraBytes[i])
                        }
                    }
                    largest = max(largest, abs(Double(sum)) / 64)
                }
            }
        }
        return largest
    }

    /// Mean difference per channel, in 8-bit sRGB levels.
    private func meanDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Double {
        var sum = 0
        for i in 0..<(a.width * a.height) {
            for c in 0..<3 { sum += abs(Int(a.bgraBytes[i * 4 + c]) - Int(b.bgraBytes[i * 4 + c])) }
        }
        return Double(sum) / Double(a.width * a.height * 3)
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }
}

import Geometry
import Testing
import simd
@testable import Renderer

@Suite struct OffscreenImageTests {
    /// Looking straight down -Z at the origin from 10 mm away.
    let camera = Camera(position: [0, 0, 10], target: [0, 0, 0], fieldOfView: .pi / 4, near: 1, far: 100)

    @Test func offscreenFrameHasTheRequestedSize() throws {
        let image = try FrameRenderer().renderOffscreen(RenderScene(camera: camera, items: []),
                                                        width: 320, height: 200)
        #expect(image.width == 320)
        #expect(image.height == 200)
        #expect(image.bgraBytes.count == 320 * 200 * 4)
    }

    /// The background goes through linear color and back to sRGB; it must come out as stored.
    @Test func backgroundComesOutInItsSRGBColor() throws {
        let image = try FrameRenderer().renderOffscreen(RenderScene(camera: camera, items: []),
                                                        width: 64, height: 48)
        expectBackground(image, at: [(0, 0), (63, 47), (32, 24)])
    }

    /// A small slab facing the camera covers the middle of the frame, lit (brighter than the
    /// background), while the corners stay background.
    @Test func meshIsDrawnWhereTheCameraSeesIt() throws {
        let renderer = try FrameRenderer()
        let square = Outline(outer: [[-1, -1], [1, -1], [1, 1], [-1, 1]])
        let slab = try renderer.upload(Extrusion.mesh(of: square, thickness: 0.2))
        let scene = RenderScene(camera: camera, items: [
            DrawItem(mesh: slab, transform: matrix_identity_float4x4, material: .dielectric([0.5, 0.5, 0.5], roughness: 0.5))])
        let image = try renderer.renderOffscreen(scene, width: 64, height: 48)
        let center = image.pixel(x: 32, y: 24)
        #expect(Int(center.red) > Int(FrameRenderer.backgroundSRGB.red) + 40)
        expectBackground(image, at: [(0, 0), (63, 0), (0, 47), (63, 47)])
    }

    /// A material with an impossible value (here a negative oxide film) is refused rather than
    /// drawn oddly.
    @Test func anImpossibleMaterialIsRefused() throws {
        let renderer = try FrameRenderer()
        let square = Outline(outer: [[-1, -1], [1, -1], [1, 1], [-1, 1]])
        let slab = try renderer.upload(Extrusion.mesh(of: square, thickness: 0.2))
        let scene = RenderScene(camera: camera, items: [
            DrawItem(mesh: slab, transform: matrix_identity_float4x4, material: .bluedSteel(roughness: 0.1, filmThickness: -5))])
        #expect(throws: RendererError.self) { try renderer.renderOffscreen(scene, width: 64, height: 48) }
    }

    private func expectBackground(_ image: OffscreenImage, at points: [(Int, Int)]) {
        let expected = FrameRenderer.backgroundSRGB
        for (x, y) in points {
            let p = image.pixel(x: x, y: y)
            #expect(abs(Int(p.red) - Int(expected.red)) <= 1)
            #expect(abs(Int(p.green) - Int(expected.green)) <= 1)
            #expect(abs(Int(p.blue) - Int(expected.blue)) <= 1)
            #expect(p.alpha == 255)
        }
    }
}

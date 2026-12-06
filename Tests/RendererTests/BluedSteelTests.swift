import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Blued steel (step 7c-2): steel under a thin oxide film, whose interference colors it. A floor
/// of it and one of plain polished steel are seen from the same place, far off through a narrow
/// lens so the viewing angle hardly changes across the image, and their colors compared channel
/// by channel: the ratio is what the film does, whatever the studio reflected there looks like.
@Suite struct BluedSteelTests {
    static let size = (width: 64, height: 48)
    static let steel = Material.metal(Material.steel, roughness: 0.15)
    static let blued = Material.bluedSteel(roughness: 0.15)

    /// Seen face on, the film reflects blue far better than red: deep blue.
    @Test func bluedSteelIsBlueSeenFaceOn() throws {
        let ratio = try filmRatio(viewedFrom: 0)
        #expect(ratio.z > 0.2, "\(ratio)")
        #expect(ratio.x < 0.1 * ratio.z && ratio.y < 0.5 * ratio.z, "\(ratio)")
    }

    /// At a slant the light's path through the film is shorter, so the color slides from blue
    /// towards purple: red gains on blue. (The film model gives red / blue 0 face on, about 0.6 at
    /// 80°: `docs/features/blued-steel.md`.)
    @Test func bluedSteelTurnsPurpleAtASlant() throws {
        let faceOn = try filmRatio(viewedFrom: 0)
        let slant = try filmRatio(viewedFrom: 80 * .pi / 180)
        let redShare = (faceOn: faceOn.x / faceOn.z, slant: slant.x / slant.z)
        #expect(redShare.slant > redShare.faceOn + 0.1, "face on \(faceOn), at 80° \(slant)")
    }

    /// No film is plain steel: the same material, so the same picture.
    @Test func noFilmIsPlainSteel() {
        #expect(Material.bluedSteel(roughness: 0.15, filmThickness: 0) == Self.steel)
    }

    /// The blued floor's mean linear color over the steel floor's, seen from `angle` off the
    /// floor's normal, lit by the studio.
    private func filmRatio(viewedFrom angle: Float) throws -> SIMD3<Float> {
        let renderer = try FrameRenderer()
        let camera = Camera(position: 40 * SIMD3(0, -sin(angle), cos(angle)), target: .zero,
                            fieldOfView: 0.05, near: 1, far: 100)
        func mean(_ material: Material) throws -> SIMD3<Float> {
            let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
            var place = matrix_identity_float4x4
            place.columns.3 = [0, 0, -0.5, 1]
            let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                                 transform: place, material: material)
            let image = try renderer.renderOffscreen(RenderScene(camera: camera, items: [floor]),
                                                     width: Self.size.width, height: Self.size.height, lighting: .studio)
            var sum = SIMD3<Float>.zero
            for y in 0..<Self.size.height {
                for x in 0..<Self.size.width {
                    let p = image.pixel(x: x, y: y)
                    sum += Material.linear(fromSRGB: SIMD3(Float(p.red), Float(p.green), Float(p.blue)) / 255)
                }
            }
            return sum / Float(Self.size.width * Self.size.height)
        }
        return try mean(Self.blued) / mean(Self.steel)
    }
}

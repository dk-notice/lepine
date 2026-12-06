import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Machined finishes (step 7c-1): grooves that stretch reflections, laid out in a pattern on a
/// part's flat faces. A floor is seen from 45° above, from far off through a narrow lens so the
/// view hardly changes across it, and its brightness is read at chosen points of the floor.
///
/// A pattern that repeats every `period` along a direction gives (nearly) the same brightness
/// at points a period apart, and different brightness half a period apart; a plain floor gives
/// nearly the same everywhere.
@Suite struct FinishTests {
    let camera = Camera(position: [0, -30, 30], target: [0, 0, 0], fieldOfView: 0.25, near: 1, far: 100)
    static let size = (width: 256, height: 192)

    static let rhodium = Material.metal(Material.rhodium, roughness: 0.28)

    /// Côtes de Genève stripes are 2 mm wide: across them the light repeats every 2 mm.
    @Test func cotesDeGeneveStripesRepeatAtTheirWidth() throws {
        let image = try render(Self.rhodium.finished(.cotesDeGeneve, anisotropy: 0.7))
        let across = simd_normalize(SIMD2<Float>(-0.45, 1))
        let (whole, half) = differences(image, along: across, period: 2.0)
        #expect(whole < 0.4 * half, "a period apart \(whole), half a period \(half)")
        #expect(half > 0.02)
    }

    /// Perlage spots stand 0.7 mm apart in rows and columns, so the light repeats every 0.7 mm
    /// both ways.
    @Test func perlageSpotsRepeatAtTheirSpacing() throws {
        let image = try render(Self.rhodium.finished(.perlage, anisotropy: 0.6))
        for direction in [SIMD2<Float>(1, 0), [0, 1]] {
            let (whole, half) = differences(image, along: direction, period: 0.7)
            #expect(whole < 0.4 * half, "\(direction): a period apart \(whole), half a period \(half)")
            #expect(half > 0.02)
        }
    }

    /// Circular graining makes the light change round the center (a highlight along a radius),
    /// where a plain floor is nearly the same all round.
    @Test func circularGrainingVariesRoundItsCenter() throws {
        let center = SIMD2<Float>(0.5, -0.3)
        let grained = try render(Self.rhodium.finished(.circularGraining(center: center), anisotropy: 0.6))
        let plain = try render(Self.rhodium)
        func spread(_ image: OffscreenImage) -> Float {
            let ring = (0..<72).map { k -> Float in
                let a = Float(k) * 2 * .pi / 72
                return brightness(image, at: center + 1.0 * SIMD2(cos(a), sin(a)))
            }
            return ring.max()! - ring.min()!
        }
        #expect(spread(grained) > 3 * spread(plain), "grained \(spread(grained)), plain \(spread(plain))")
    }

    /// A finish is only on flat faces: a part's sides stay as they would be plain. A raised
    /// block's front side, seen from the camera, is the same finished or not.
    @Test func sidesStayPlain() throws {
        let renderer = try FrameRenderer()
        func side(_ material: Material) throws -> SIMD3<Float> {
            let block = Outline(outer: [[-3, -1], [3, -1], [3, 1], [-3, 1]])
            let item = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: block, thickness: 2)),
                                transform: matrix_identity_float4x4, material: material)
            let image = try renderer.renderOffscreen(RenderScene(camera: camera, items: [item]),
                                                     width: Self.size.width, height: Self.size.height, lighting: .studio,
                                            antialiasing: false)
            // The front face, y = -1, from z = -0.8 to 0.8.
            return (0..<9).map { k in color(image, at: [Float(k) * 0.5 - 2, -1, Float(k % 3) * 0.6 - 0.6]) }
                .reduce(.zero, +)
        }
        let plain = try side(Self.rhodium)
        for finish in [Material.Finish.cotesDeGeneve, .perlage, .circularGraining(center: .zero)] {
            #expect(try side(Self.rhodium.finished(finish, anisotropy: 0.7)) == plain, "\(finish)")
        }
    }

    // MARK: - Scenes and measurements

    /// A 40 mm square floor, its top face at z = 0, lit by the studio alone. Without
    /// antialiasing, so each pixel shows the point at its center: supersampled, a pixel on the
    /// sharp boundary between two perlage spots averages both, by an amount that depends on where
    /// the boundary falls in the pixel, which differs from one period to the next (0.7 mm is
    /// 12.7 pixels here).
    private func render(_ material: Material) throws -> OffscreenImage {
        let renderer = try FrameRenderer()
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        var place = matrix_identity_float4x4
        place.columns.3 = [0, 0, -0.5, 1]
        let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                             transform: place, material: material)
        return try renderer.renderOffscreen(RenderScene(camera: camera, items: [floor]),
                                            width: Self.size.width, height: Self.size.height, lighting: .studio,
                                            antialiasing: false)
    }

    /// Mean brightness difference between points `period` apart along `direction`, and between
    /// points half a period apart, over a line of points across the middle of the view.
    private func differences(_ image: OffscreenImage, along direction: SIMD2<Float>, period: Float)
        -> (whole: Float, half: Float) {
        var whole: Float = 0, half: Float = 0
        let steps = 120
        for k in 0..<steps {
            let p = direction * (Float(k) / Float(steps) * 2 * period - period)
            let here = brightness(image, at: p)
            whole += abs(here - brightness(image, at: p + direction * period))
            half += abs(here - brightness(image, at: p + direction * period / 2))
        }
        return (whole / Float(steps), half / Float(steps))
    }

    private func brightness(_ image: OffscreenImage, at p: SIMD2<Float>) -> Float {
        simd_dot(color(image, at: SIMD3(p.x, p.y, 0)), [0.2126, 0.7152, 0.0722])
    }

    /// The linear color of the pixel showing world point `p`.
    private func color(_ image: OffscreenImage, at p: SIMD3<Float>) -> SIMD3<Float> {
        let aspect = Float(Self.size.width) / Float(Self.size.height)
        let clip = camera.projectionMatrix(aspectRatio: aspect) * camera.viewMatrix * SIMD4(p, 1)
        let ndc = SIMD2(clip.x, clip.y) / clip.w
        let x = Int((ndc.x * 0.5 + 0.5) * Float(Self.size.width))
        let y = Int((0.5 - ndc.y * 0.5) * Float(Self.size.height))
        let pixel = image.pixel(x: min(max(x, 0), Self.size.width - 1), y: min(max(y, 0), Self.size.height - 1))
        return Material.linear(fromSRGB: SIMD3(Float(pixel.red), Float(pixel.green), Float(pixel.blue)) / 255)
    }
}

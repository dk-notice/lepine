import Geometry
import Testing
import simd
@testable import Renderer

/// Clear parts (step 7c-3): ray-traced, light passes into ruby, is bent at its faces, absorbed on
/// the way through, and comes out to whatever lies beyond.
///
/// Each scene is a ruby slab over a floor, seen from 2 mm above as in `RayTracingTests`: 4 mm of
/// floor fill the image's 96 rows, so 1 mm is 24 pixels, and the slab covers the whole view.
@Suite struct RubyRefractionTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 128, height: 96)
    static let lighting = Lighting.rayTraced(samplesPerPixel: 64)

    /// Ruby as the movement's jewels are: corundum's reflectance, ruby's absorption and glow.
    static let ruby = Material.dielectric([0.55, 0.03, 0.06], roughness: 0.05, reflectance: Material.rubyReflectance)
        .clear(absorption: Material.rubyAbsorption, fluorescence: Material.rubyFluorescence)
    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let matteBlack = Material.dielectric([0.02, 0.02, 0.02], roughness: 1)

    /// Under a slab 0.5 mm thick, the floor's left half is white and its right half black. Seen
    /// through clear ruby, in red (the color ruby lets through) and without its glow (which is
    /// the same over both halves), the two halves differ greatly; the same slab made opaque (no
    /// absorption, so the tracing gives it diffuse light as before step 7c-3) hides the floor, so
    /// the two halves look alike.
    @Test func aClearSlabShowsTheFloorBeneathIt() throws {
        let renderer = try FrameRenderer()
        func halves(_ material: Material) throws -> (left: Float, right: Float) {
            let items = [try floor(Self.matteWhite, x: -20..<0, renderer), try floor(Self.matteBlack, x: 0..<20, renderer),
                         try slab(material, thickness: 0.5, renderer)]
            let image = try render(items, renderer)
            return (meanColor(image, rows: 0..<Self.size.height, columns: 8..<48).x,
                    meanColor(image, rows: 0..<Self.size.height, columns: 80..<120).x)
        }
        var glowless = Self.ruby
        glowless.fluorescence = 0
        let clear = try halves(glowless)
        var opaque = glowless
        opaque.absorption = .zero
        let hidden = try halves(opaque)
        #expect(clear.left > 3 * clear.right)
        #expect(hidden.left < 1.2 * hidden.right)
    }

    /// Over a white floor, light crosses a slab 1.2 mm thick six times as far as one 0.2 mm thick,
    /// so the thick slab is darker and redder (Beer–Lambert: ruby absorbs green most, red least).
    @Test func thickerRubyIsDarkerAndRedder() throws {
        let renderer = try FrameRenderer()
        func color(thickness: Double) throws -> SIMD3<Float> {
            let image = try render([try floor(Self.matteWhite, x: -20..<20, renderer),
                                    try slab(Self.ruby, thickness: thickness, renderer)], renderer)
            return meanColor(image, rows: 0..<Self.size.height, columns: 0..<Self.size.width)
        }
        let thin = try color(thickness: 0.2), thick = try color(thickness: 1.2)
        #expect(thick.y < 0.8 * thin.y)
        #expect(thick.x / thick.y > 1.5 * (thin.x / thin.y))
    }

    /// Ruby's fluorescence gives back absorbed green and blue as red: over a white floor the same
    /// slab with its fluorescence comes out brighter in red and redder against blue. (Green and
    /// blue don't stay exactly as they were: the tone mapping compresses a bright pixel as a
    /// whole. Measured: red 0.67 to 0.90, blue 0.62 to 0.53, linear.)
    @Test func fluorescenceAddsRedOnly() throws {
        let renderer = try FrameRenderer()
        func color(_ material: Material) throws -> SIMD3<Float> {
            let image = try render([try floor(Self.matteWhite, x: -20..<20, renderer),
                                    try slab(material, thickness: 0.5, renderer)], renderer)
            return meanColor(image, rows: 0..<Self.size.height, columns: 0..<Self.size.width)
        }
        var dull = Self.ruby
        dull.fluorescence = 0
        let glowing = try color(Self.ruby), plain = try color(dull)
        #expect(glowing.x > 1.2 * plain.x)
        #expect(glowing.x / glowing.z > 1.2 * (plain.x / plain.z))
    }

    /// Seen from 60° off straight down, many paths meet the slab's far faces beyond the critical
    /// angle (about 35° in ruby) and reflect inside: no pixel may come out black or uncovered, as
    /// it would if such paths were lost or produced a NaN.
    @Test func aSlantedViewThroughRubyHasNoHoles() throws {
        let renderer = try FrameRenderer()
        let slanted = Camera(position: [0, -3.46, 2], target: [0, 0, 0], fieldOfView: 0.5, near: 0.1, far: 100)
        let items = [try floor(Self.matteWhite, x: -20..<20, renderer), try slab(Self.ruby, thickness: 0.5, renderer)]
        let image = try renderer.renderOffscreen(RenderScene(camera: slanted, items: items),
                                                 width: Self.size.width, height: Self.size.height, lighting: Self.lighting)
        var darkest = Float.infinity
        for y in 0..<Self.size.height {
            for x in 0..<Self.size.width {
                let p = image.pixel(x: x, y: y)
                darkest = min(darkest, Float(p.red) + Float(p.green) + Float(p.blue))
            }
        }
        #expect(darkest > 60)
    }

    /// In the window, ruby's refracted light can't be had noise-free each frame (the studio-only
    /// light leaves it out), so it is all averaged over frames: 32 accumulated frames of the
    /// slab over the two-toned floor come close to the 1024-sample still.
    @Test func accumulatedRubyComesCloseToTheManySampleStill() throws {
        let renderer = try FrameRenderer()
        let items = [try floor(Self.matteWhite, x: -20..<0, renderer), try floor(Self.matteBlack, x: 0..<20, renderer),
                     try slab(Self.ruby, thickness: 0.5, renderer)]
        let scene = RenderScene(camera: camera, items: items)
        let still = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let history = FrameHistory()
        var last: OffscreenImage?
        for _ in 0..<32 {
            last = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                lighting: .live(.accumulation), history: history)
        }
        #expect(meanDifference(try #require(last), still) < 6)
    }

    // MARK: - Scenes and measurements

    /// A floor 40 mm deep over `x`, its top face at z = 0.
    private func floor(_ material: Material, x: Range<Double>, _ renderer: FrameRenderer) throws -> DrawItem {
        let outline = Outline(outer: [[x.lowerBound, -20], [x.upperBound, -20], [x.upperBound, 20], [x.lowerBound, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: outline, thickness: 1)),
                        transform: translation(0, 0, -0.5), material: material)
    }

    /// A 40 mm square slab, its bottom face 0.3 mm above the floor.
    private func slab(_ material: Material, thickness: Double, _ renderer: FrameRenderer) throws -> DrawItem {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: thickness)),
                        transform: translation(0, 0, Float(0.3 + thickness / 2)), material: material)
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }

    private func render(_ items: [DrawItem], _ renderer: FrameRenderer) throws -> OffscreenImage {
        try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                     width: Self.size.width, height: Self.size.height, lighting: Self.lighting)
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

    /// Mean difference per channel, in 8-bit sRGB levels.
    private func meanDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Double {
        var sum = 0
        for i in 0..<(a.width * a.height) {
            for c in 0..<3 { sum += abs(Int(a.bgraBytes[i * 4 + c]) - Int(b.bgraBytes[i * 4 + c])) }
        }
        return Double(sum) / Double(a.width * a.height * 3)
    }
}

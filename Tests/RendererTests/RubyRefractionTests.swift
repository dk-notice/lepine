import Geometry
import Movement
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
    /// Ruby as pale as the color measured by Yuan, Guo and Liu (`Material.rubyAbsorption`'s
    /// starting point), without its glow, so light that crosses it is not all absorbed.
    static let paleRuby = Material.dielectric([0.55, 0.03, 0.06], roughness: 0.05, reflectance: Material.rubyReflectance)
        .clear(absorption: [0.08, 0.70, 0.38])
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

    /// A ruby prism seen straight down: light entering its flat top meets its 45° face beyond
    /// the critical angle (about 35° in ruby), reflects in full and leaves through its upright
    /// side, so the view through the top shows the studio beside it. If such reflections were
    /// lost, the top would show only its own faint reflection. Pale ruby without its glow, so
    /// the light that crosses it isn't all absorbed. Also no pixel may be black (a lost path or
    /// a NaN).
    @Test func aPrismReflectsLightInsideIt() throws {
        let renderer = try FrameRenderer()
        // Cross-section in x and z, extruded 40 mm along y: top face at z = 1, the 45° face
        // from (−1.5, 1) down to (1.5, −2), the upright side at x = 1.5.
        let triangle = Outline(outer: [[-1.5, 1], [1.5, -2], [1.5, 1]])
        var standUp = matrix_identity_float4x4  // turns the outline's y into z
        standUp.columns.1 = [0, 0, 1, 0]
        standUp.columns.2 = [0, -1, 0, 0]
        let prism = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: triangle, thickness: 40)),
                             transform: standUp, material: Self.paleRuby)
        let image = try render([prism], renderer)
        // The middle of the top face, where every pixel's ray meets the 45° face.
        let middle = meanColor(image, rows: 24..<72, columns: 32..<96)
        var darkest = Float.infinity
        for y in 24..<72 {
            for x in 32..<96 {
                let p = image.pixel(x: x, y: y)
                darkest = min(darkest, Float(p.red) + Float(p.green) + Float(p.blue))
            }
        }
        // Measured: brightness 0.14 (red 0.26), darkest pixel 52; with internal reflections
        // lost, 0.06 and 8 (one-off, step 7c-3).
        #expect(simd_dot(middle, [0.2126, 0.7152, 0.0722]) > 0.1)
        #expect(darkest > 30)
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
        let difference = meanDifference(try #require(last), still)
        print("MEASURE accumulatedRuby \(difference)")
        #expect(difference < 6, "\(difference) levels from the still")
    }

    /// A jewel is a frame part with steps (oil sink, chamfer). Stacked as slabs, it would have
    /// faces inside the ruby where two slabs meet, which the tracing takes for the ruby's edge:
    /// a ray leaves early, skipping absorption, or reflects off a mirror that isn't there. A
    /// turned part has none (step 12-2), so a clear disc turned as two rings, one on the other,
    /// renders as the same disc turned as one ring. Measured: 0 levels apart turned; 6.5 levels
    /// as two slabs (one-off, step 12-2).
    @Test func aClearPartTurnedAsTwoRingsRendersAsOne() throws {
        let renderer = try FrameRenderer()
        func image(_ rings: [FramePart.Turning.Ring]) throws -> OffscreenImage {
            let disc = FramePart("disc", turnedAbout: [0, 0], rings: rings, metal: .ruby)
            let item = DrawItem(mesh: try renderer.upload(FramePartShape.mesh(for: disc)),
                                transform: matrix_identity_float4x4, material: Self.ruby)
            return try render([try floor(Self.matteWhite, x: -20..<0, renderer),
                               try floor(Self.matteBlack, x: 0..<20, renderer), item], renderer)
        }
        let one = try image([.init(inner: 0, outer: 20, from: 0.3, to: 0.8)])
        let two = try image([.init(inner: 0, outer: 20, from: 0.3, to: 0.55), .init(inner: 0, outer: 20, from: 0.55, to: 0.8)])
        let difference = meanDifference(one, two)
        print("MEASURE twoRings \(difference)")
        #expect(difference < 1, "\(difference) levels apart")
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

    /// Mean difference per channel, in 8-bit sRGB levels.
    private func meanDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Double {
        var sum = 0
        for i in 0..<(a.width * a.height) {
            for c in 0..<3 { sum += abs(Int(a.bgraBytes[i * 4 + c]) - Int(b.bgraBytes[i * 4 + c])) }
        }
        return Double(sum) / Double(a.width * a.height * 3)
    }
}

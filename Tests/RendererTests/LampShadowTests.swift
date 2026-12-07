import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// The lamps' shadows (step 13a): the studio's two bright lamps split off (`StudioLamps`) and
/// shadow rays aimed at them, so a part's shadow falls away from them; and Lighting → Ray Tracing →
/// Shadows, where a part a reflection meets only darkens.
///
/// The scenes are seen straight down from 2 mm, as in `RayTracingTests`: 4 mm of floor fill the
/// image's 96 rows, so 1 mm is 24 pixels, x to the right and y up.
@Suite struct LampShadowTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 128, height: 96)
    static let lighting = Lighting.rayTraced(samplesPerPixel: 256)
    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let mirror = Material.metal(Material.steel, roughness: 0.05)

    /// The split: the lamps hold a small share of the studio's light in few pixels, every lamp
    /// pixel is over the threshold, and the running sum used to pick them rises to 1.
    @Test func theLampsAreTheStudiosBrightestPixels() throws {
        let image = try StudioEnvironment.studioImage.get()
        let lamps = try StudioEnvironment.studioLamps.get()
        var light = 0.0, sphere = 0.0
        for row in 0..<image.height {
            let theta = (Double(row) + 0.5) / Double(image.height) * .pi
            let omega = (2 * .pi / Double(image.width)) * (.pi / Double(image.height)) * sin(theta)
            for column in 0..<image.width {
                let i = (row * image.width + column) * 4
                light += Double(0.2126 * image.pixels[i] + 0.7152 * image.pixels[i + 1] + 0.0722 * image.pixels[i + 2]) * omega
                sphere += omega
            }
        }
        let share = Double(lamps.power) / light
        #expect(share > 0.02 && share < 0.2, "lamps: \(share * 100)% of the light")
        #expect(lamps.texels.count > 100 && lamps.texels.count < 5000)
        let limit = Double(StudioLamps.threshold) * light / sphere
        for texel in lamps.texels {
            let i = Int(texel) * 4
            let y = 0.2126 * image.pixels[i] + 0.7152 * image.pixels[i + 1] + 0.0722 * image.pixels[i + 2]
            #expect(Double(y) > limit)
        }
        #expect(zip(lamps.cumulative, lamps.cumulative.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(abs((lamps.cumulative.last ?? 0) - 1) < 1e-5)
    }

    /// A post on a matte floor: with the lamps' shadow rays, the spot where the brightest lamp's
    /// shadow falls (away from it) is darker against its mirror spot on the lamp's side than
    /// without them. The lamps hold under a tenth of the studio's light, so the post's whole
    /// shadow follows the rest of the studio; only the difference shows the lamp. Measured: 10.1
    /// levels darker with lamp shadows, 2.5 lighter without (step 13a).
    @Test func aPostShadowsTheFloorAwayFromTheLamp() throws {
        let renderer = try FrameRenderer()
        let lamp = try brightestLampOnTheFloor()
        let height: Float = 0.6
        // Where the post's top casts its shadow, and the mirror spot on the lamp's side.
        let reach = SIMD2(lamp.x, lamp.y) * (height / lamp.z)
        let floor = try floorItem(Self.matteWhite, renderer)
        let postOutline = Outline(outer: [[-0.1, -0.1], [0.1, -0.1], [0.1, 0.1], [-0.1, 0.1]])
        let post = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: postOutline, thickness: Double(height))),
                            transform: translation(0, 0, height / 2), material: Self.matteWhite)
        func farAgainstNear(_ effects: LightingEffects) throws -> Float {
            let image = try render([floor, post], effects, renderer)
            return meanGreen(image, around: -reach * 0.75) - meanGreen(image, around: reach * 0.75)
        }
        let lamps = try farAgainstNear(.all), without = try farAgainstNear(LightingEffects(lampShadows: false))
        #expect(lamps < without - 3, "far against near: \(lamps) with lamp shadows, \(without) without")
    }

    /// Where every ray from the floor is blocked, the lamps' share taken away adds up to their
    /// blurred light: a metal floor is as dark with lamp shadows as without (measured within 1
    /// level), and a matte one no lighter (52.7 against 60.5: without them, the blurred studio
    /// taken away for a blocked diffuse ray leaves some light in a closed gap). The camera sits
    /// between the floor and a roof 0.6 mm above it, 20 mm wide each way. A mismatch between the
    /// light taken away and the light the studio gives showed here as light (rays drawn from the
    /// surface's true lobe) or as black and blue patches (the exact roughness's lobe rather than
    /// the stored levels' blend) (step 13a).
    @Test(arguments: [matteWhite, mirror, Material.metal(Material.gold, roughness: 0.3)])
    func aClosedGapIsAsDarkWithLampShadows(_ material: Material) throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 0.85), material: Self.matteWhite)
        let inside = Camera(position: [0, 0, 0.5], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.05, far: 100)
        let scene = RenderScene(camera: inside, items: [try floorItem(material, renderer), roof])
        func meanLevel(_ effects: LightingEffects) throws -> Float {
            let image = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                     lighting: Self.lighting, effects: effects)
            return meanColor(image, rows: 0..<Self.size.height, columns: 0..<Self.size.width).y
        }
        let lamps = try meanLevel(.all), without = try meanLevel(LightingEffects(lampShadows: false))
        #expect(lamps <= without + 2, "\(lamps) with lamp shadows, \(without) without")
        if material.metallic == 1 { #expect(lamps >= without - 2) }
    }

    /// Lighting → Ray Tracing → Shadows: a red block beside a mirror floor darkens the floor where it
    /// is reflected, but isn't seen in it (its red is, with reflections; `RayTracingTests`).
    @Test func shadowsAloneShowNoReflectedPart() throws {
        let renderer = try FrameRenderer()
        let blockOutline = Outline(outer: [[-20, 2.5], [20, 2.5], [20, 4], [-20, 4]])
        let block = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: blockOutline, thickness: 6)),
                             transform: translation(0, 0, 3),
                             material: .dielectric([0.8, 0.02, 0.02], roughness: 0.5))
        let items = [try floorItem(Self.mirror, renderer), block]
        let reflections = try render(items, .all, renderer)
        let shadows = try render(items, LightingEffects(reflections: false), renderer)
        let rows = 0..<24, columns = 0..<Self.size.width
        let withReflections = meanColor(reflections, rows: rows, columns: columns)
        let alone = meanColor(shadows, rows: rows, columns: columns)
        #expect(withReflections.x > 1.5 * withReflections.z)
        #expect(alone.x < 1.2 * alone.z)
        #expect(alone.x + alone.y + alone.z < withReflections.x + withReflections.y + withReflections.z)
    }

    // MARK: - Scenes and measurements

    /// The direction of the brightest lamp that lights the floor's top face (+Z) steeply, from
    /// the lamp pixels and the studio's turn as the shaders place them (`lampDirection`).
    private func brightestLampOnTheFloor() throws -> SIMD3<Float> {
        let lamps = try StudioEnvironment.studioLamps.get()
        var best: (power: Float, direction: SIMD3<Float>)?
        for (k, texel) in lamps.texels.enumerated() {
            let power = lamps.cumulative[k] - (k == 0 ? 0 : lamps.cumulative[k - 1])
            let column = Int(texel) % lamps.width, row = Int(texel) / lamps.width
            let theta = (Float(row) + 0.5) / Float(lamps.height) * .pi
            let phi = ((Float(column) + 0.5) / Float(lamps.width) - 0.5) * 2 * .pi
            let d = SIMD3(sin(theta) * sin(phi), cos(theta), -sin(theta) * cos(phi))  // directionFromEquirect
            let turn = FrameRenderer.environmentTurn, c = cos(turn), s = sin(turn)
            let world = SIMD3(c * d.x + s * d.z, d.y, -s * d.x + c * d.z)  // inStudio, turned back
            guard world.z > 0.5 else { continue }
            if best == nil || power > best!.power { best = (power, world) }
        }
        return try #require(best).direction
    }

    /// The mean green level in a disc of radius 0.1 mm round a point on the floor (mm).
    private func meanGreen(_ image: OffscreenImage, around point: SIMD2<Float>) -> Float {
        var sum: Float = 0, count: Float = 0
        for y in 0..<image.height {
            for x in 0..<image.width {
                let p = SIMD2(Float(x) - 63.5, 47.5 - Float(y)) / 24
                guard distance(p, point) < 0.1 else { continue }
                sum += Float(image.pixel(x: x, y: y).green)
                count += 1
            }
        }
        return sum / max(count, 1)
    }

    private func floorItem(_ material: Material, _ renderer: FrameRenderer) throws -> DrawItem {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                        transform: translation(0, 0, -0.5), material: material)
    }

    private func render(_ items: [DrawItem], _ effects: LightingEffects, _ renderer: FrameRenderer) throws -> OffscreenImage {
        try renderer.renderOffscreen(RenderScene(camera: camera, items: items), width: Self.size.width,
                                     height: Self.size.height, lighting: Self.lighting, effects: effects)
    }

    private func meanGreen(_ image: OffscreenImage, rows: Range<Int>, columns: Range<Int>) -> Float {
        meanColor(image, rows: rows, columns: columns).y
    }

    private func meanColor(_ image: OffscreenImage, rows: Range<Int>, columns: Range<Int>) -> SIMD3<Float> {
        var sum = SIMD3<Float>.zero
        for y in rows {
            for x in columns {
                let p = image.pixel(x: x, y: y)
                sum += SIMD3(Float(p.red), Float(p.green), Float(p.blue))
            }
        }
        return sum / Float(rows.count * columns.count)
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }
}

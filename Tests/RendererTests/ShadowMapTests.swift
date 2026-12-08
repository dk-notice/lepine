import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Cast shadows without ray tracing (step 13b-1, `ShadowMaps`): the studio's two lamps and its
/// softbox shadow the parts by shadow maps. Checked against the ray-traced picture of the same
/// scenes where the ray tracing is exact: where a lamp's shadow falls (its aimed rays) and what a
/// polished floor shows (its reflection rays). Not for how dark a matte surface's shadow is: a
/// blocked diffuse ray takes away the studio blurred to roughness 0.6, which spreads the
/// softbox's light over half the sky, and its aimed rays carry only the lamps' light above 50
/// times the mean, so its matte shadows are lighter than the light hidden. There the light the
/// lamp or softbox gives the floor is the measure.
///
/// The scenes are a post 0.6 mm tall on a floor, seen straight down from 2 mm, from the back
/// (the floor's face +Z, which the brighter lamp lights) or from the dial side (−Z, which the
/// softbox lights). 4 mm of floor fill the image's 192 rows, so 1 mm is 48 pixels, x to the right
/// and y up; seen from the dial side the world's +X is on the left.
@Suite struct ShadowMapTests {
    static let size = (width: 256, height: 192)
    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let mirror = Material.metal(Material.steel, roughness: 0.05)
    static let postHeight: Float = 0.6
    /// The shadows at full depth (`LightingEffects.shadowStrength` 1), where their place and shape
    /// are checked; `.all` has the app's fainter default.
    static let fullDepth = LightingEffects(shadowStrength: 1)

    enum Side: CaseIterable {
        case back, dial
        /// +1 from the back, −1 from the dial side: which way the floor faces.
        var sign: Float { self == .back ? 1 : -1 }
    }

    /// Where nothing is in the way, the light is as without shadows: a floor alone, matte and
    /// polished, from both sides, with and without ambient occlusion, at the default strength and
    /// full depth, differs by at most a level.
    @Test(arguments: [matteWhite, mirror])
    func anOpenFloorKeepsItsLight(_ material: Material) throws {
        let renderer = try FrameRenderer()
        for side in Side.allCases {
            let scene = RenderScene(camera: camera(side), items: [try floor(material, side, renderer)])
            for lighting in [Lighting.studio, .studioWithOcclusion] {
                let without = try render(scene, lighting, LightingEffects(lampShadows: false), renderer)
                for effects in [LightingEffects.all, Self.fullDepth] {
                    let with = try render(scene, lighting, effects, renderer)
                    #expect(largestDifference(with, without) <= 1, "\(side) \(lighting) \(effects.shadowStrength)")
                }
            }
        }
    }

    /// The brighter lamp's shadow from the back: where the post's top casts it the floor is darker
    /// than without shadows, and the mirror spot on the lamp's side isn't, as the ray tracing's
    /// aimed lamp rays have it (its picture with lamp shadows against without, reflections off).
    /// Those carry only the lamp's light above 50 times the mean, so at full depth the shadow here
    /// is at least as dark, and no more than twice. Measured: 17.9 levels darker, ray-traced 11.6
    /// (step 13b-1). The default strength, 0.4, takes about that share of it (tone mapping bends
    /// the levels): measured 4.8 levels darker.
    @Test func theLampsShadowFallsWhereRayTracingPutsIt() throws {
        let renderer = try FrameRenderer()
        let lamp = try light(lightingTheFloorFrom: .back)
        let spot = shadowSpot(of: lamp, side: .back)
        let scene = try postScene(.back, floor: Self.matteWhite, renderer)
        let with = try render(scene, .studio, Self.fullDepth, renderer)
        let faint = try render(scene, .studio, .all, renderer)
        let without = try render(scene, .studio, LightingEffects(lampShadows: false), renderer)
        let traced = try render(scene, .rayTraced(samplesPerPixel: 256), LightingEffects(reflections: false), renderer)
        let tracedWithout = try render(scene, .rayTraced(samplesPerPixel: 256),
                                       LightingEffects(reflections: false, lampShadows: false), renderer)
        let darker = meanGreen(without, around: spot) - meanGreen(with, around: spot)
        let tracedDarker = meanGreen(tracedWithout, around: spot) - meanGreen(traced, around: spot)
        let faintDarker = meanGreen(without, around: spot) - meanGreen(faint, around: spot)
        #expect(tracedDarker > 5, "ray-traced: \(tracedDarker) levels darker")
        #expect(darker >= tracedDarker && darker <= 2 * tracedDarker, "\(darker) levels darker, ray-traced \(tracedDarker)")
        #expect(faintDarker >= 0.2 * darker && faintDarker <= 0.6 * darker, "default \(faintDarker), full \(darker)")
        #expect(abs(meanGreen(with, around: -spot) - meanGreen(without, around: -spot)) <= 2)
        #expect(abs(meanGreen(traced, around: -spot) - meanGreen(tracedWithout, around: -spot)) <= 2)
    }

    /// The softbox's shadow from the dial side: it gives over half the light a floor facing it
    /// gets (`ShadowLightTests`), and the post hides all of it from the spot where its top's
    /// shadow falls, so that spot is much darker at full depth; the mirror spot on the softbox's
    /// side isn't. At the default strength it is still plainly darker. Measured: 87.6 levels darker
    /// at full depth, 20.7 at the default.
    @Test func theSoftboxShadowIsDeepOnAMatteFloor() throws {
        let renderer = try FrameRenderer()
        let softbox = try light(lightingTheFloorFrom: .dial)
        let spot = shadowSpot(of: softbox, side: .dial)
        let scene = try postScene(.dial, floor: Self.matteWhite, renderer)
        let with = try render(scene, .studio, Self.fullDepth, renderer)
        let faint = try render(scene, .studio, .all, renderer)
        let without = try render(scene, .studio, LightingEffects(lampShadows: false), renderer)
        #expect(meanGreen(without, around: spot) - meanGreen(with, around: spot) > 30)
        #expect(meanGreen(without, around: spot) - meanGreen(faint, around: spot) > 12)
        #expect(abs(meanGreen(with, around: -spot) - meanGreen(without, around: -spot)) <= 2)
    }

    /// A polished floor shows the softbox only in its highlight, so a shadow shows only there, as
    /// with the ray tracing (reflections off, so a blocked reflection only darkens): the post's
    /// shadow off the highlight leaves the floor as it was, and a post standing so that its
    /// shadow falls on the highlight darkens it. Measured there: 253.7 → 157.5 (the rest of the
    /// studio's light still reflected), ray-traced 7.5 (step 13b-1). Checked at full depth: at the
    /// default strength the softbox's highlight is so far past white that 60% of it still is
    /// (measured 253.7 → 252.8), so the shadow hardly shows there.
    @Test func aPolishedFloorIsShadowedOnlyInItsHighlight() throws {
        let renderer = try FrameRenderer()
        let softbox = try light(lightingTheFloorFrom: .dial)
        let spot = shadowSpot(of: softbox, side: .dial)
        let scene = try postScene(.dial, floor: Self.mirror, renderer)
        let with = try render(scene, .studio, Self.fullDepth, renderer)
        let without = try render(scene, .studio, LightingEffects(lampShadows: false), renderer)
        let traced = try render(scene, .rayTraced(samplesPerPixel: 256), LightingEffects(reflections: false), renderer)
        #expect(abs(meanGreen(with, around: spot) - meanGreen(without, around: spot)) <= 2)
        #expect(abs(meanGreen(traced, around: spot) - meanGreen(without, around: spot)) <= 2)

        // The highlight: where the camera sees the softbox's center mirrored, 2 mm below it.
        let d = softbox.direction
        let highlight = SIMD2(d.x, d.y) * (2 / abs(d.z))
        let shadow = -SIMD2(d.x, d.y) * (Self.postHeight / abs(d.z)) * 0.75
        let moved = try postScene(.dial, floor: Self.mirror, at: highlight - shadow, renderer)
        let image = SIMD2(-highlight.x, highlight.y)
        let movedWith = try render(moved, .studio, Self.fullDepth, renderer)
        let movedWithout = try render(moved, .studio, LightingEffects(lampShadows: false), renderer)
        let movedTraced = try render(moved, .rayTraced(samplesPerPixel: 256), LightingEffects(reflections: false), renderer)
        #expect(meanGreen(movedWithout, around: image) > 240, "the highlight")
        #expect(meanGreen(movedWith, around: image) < meanGreen(movedWithout, around: image) - 50)
        #expect(meanGreen(movedTraced, around: image) < meanGreen(movedWithout, around: image) - 50)
    }

    /// Clear parts (rubies) cast no shadow, as with the ray tracing's shadow rays.
    @Test func aClearPostCastsNoShadow() throws {
        let renderer = try FrameRenderer()
        let lamp = try light(lightingTheFloorFrom: .back)
        let spot = shadowSpot(of: lamp, side: .back)
        let ruby = Material.dielectric([0.6, 0.05, 0.1], roughness: 0.1, reflectance: Material.rubyReflectance)
            .clear(absorption: Material.rubyAbsorption, fluorescence: Material.rubyFluorescence)
        let scene = try postScene(.back, floor: Self.matteWhite, post: ruby, renderer)
        let with = try render(scene, .studio, .all, renderer)
        let without = try render(scene, .studio, LightingEffects(lampShadows: false), renderer)
        #expect(abs(meanGreen(with, around: spot) - meanGreen(without, around: spot)) <= 1)
    }

    // MARK: - Scenes and measurements

    /// The shadow light that lights the floor most steeply from this side, in the world.
    private func light(lightingTheFloorFrom side: Side) throws -> ShadowLight {
        let lights = try StudioEnvironment.shadowLights.get().lights.map { ShadowLight($0, center: .zero, radius: 20, lightTurn: 0) }
        return try #require(lights.max { $0.direction.z * side.sign < $1.direction.z * side.sign })
    }

    /// Where on the image (mm from its center) the light's shadow of the post's top three
    /// quarters of the way out falls.
    private func shadowSpot(of light: ShadowLight, side: Side) -> SIMD2<Float> {
        let d = light.direction
        let world = -SIMD2(d.x, d.y) * (Self.postHeight / abs(d.z)) * 0.75
        return SIMD2(world.x * side.sign, world.y)
    }

    private func camera(_ side: Side) -> Camera {
        Camera(position: [0, 0, 2 * side.sign], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    }

    private func floor(_ material: Material, _ side: Side, _ renderer: FrameRenderer) throws -> DrawItem {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                        transform: translation(0, 0, -0.5 * side.sign), material: material)
    }

    /// The floor and a post 0.2 mm square standing on it at `at` (world mm).
    private func postScene(_ side: Side, floor material: Material, post: Material = matteWhite,
                           at: SIMD2<Float> = .zero, _ renderer: FrameRenderer) throws -> RenderScene {
        let outline = Outline(outer: [[-0.1, -0.1], [0.1, -0.1], [0.1, 0.1], [-0.1, 0.1]])
        let item = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: outline, thickness: Double(Self.postHeight))),
                            transform: translation(at.x, at.y, side.sign * Self.postHeight / 2), material: post)
        return RenderScene(camera: camera(side), items: [try floor(material, side, renderer), item])
    }

    private func render(_ scene: RenderScene, _ lighting: Lighting, _ effects: LightingEffects,
                        _ renderer: FrameRenderer) throws -> OffscreenImage {
        try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                     lighting: lighting, effects: effects)
    }

    /// The mean green level in a disc of radius 0.1 mm round a point of the image (mm from its
    /// center).
    private func meanGreen(_ image: OffscreenImage, around point: SIMD2<Float>) -> Float {
        var sum: Float = 0, count: Float = 0
        for y in 0..<image.height {
            for x in 0..<image.width {
                let p = SIMD2(Float(x) - 127.5, 95.5 - Float(y)) / 48
                guard distance(p, point) < 0.1 else { continue }
                sum += Float(image.pixel(x: x, y: y).green)
                count += 1
            }
        }
        return sum / max(count, 1)
    }

    private func largestDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Int {
        var largest = 0
        for y in 0..<a.height {
            for x in 0..<a.width {
                let p = a.pixel(x: x, y: y), q = b.pixel(x: x, y: y)
                largest = max(largest, abs(Int(p.red) - Int(q.red)), abs(Int(p.green) - Int(q.green)),
                              abs(Int(p.blue) - Int(q.blue)))
            }
        }
        return largest
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }
}

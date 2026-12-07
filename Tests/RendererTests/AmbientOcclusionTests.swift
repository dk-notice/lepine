import Geometry
import Testing
import simd
@testable import Renderer

/// Screen-space ambient occlusion (step 7b-3, GTAO since step 13b-2): without ray tracing, the floor beside a wall goes
/// dark where the ray-traced light goes dark, and open faces keep the plain studio light.
///
/// Each scene is a floor seen straight down from 10 mm above it, with a 90° vertical field: the
/// image spans y = -10 (bottom) to 10 (top) and x = ±13.3, about 0.21 mm a pixel, x = 0 at
/// column 64.
@Suite struct AmbientOcclusionTests {
    let camera = Camera(position: [0, 0, 10], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 128, height: 96)

    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let mirror = Material.metal(Material.steel, roughness: 0.05)

    /// A floor alone has nothing near it to occlude it: with occlusion it must look exactly as
    /// without. Fails if a flat face shades itself (samples off their slice, the rebuilt normals,
    /// two slices' estimate not divided by their open sky) or the occluded shading drifts from the
    /// plain one.
    @Test(arguments: [matteWhite, mirror])
    func aLoneFloorKeepsTheStudioLight(_ floor: Material) throws {
        let renderer = try FrameRenderer()
        let items = [try floorItem(floor, renderer)]
        let plain = try render(items, .studio, renderer)
        let occluded = try render(items, .studioWithOcclusion, renderer)
        let largest = zip(plain.bgraBytes, occluded.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(largest <= 2)
    }

    /// A block 1 mm high on the right half (x > 0; its side faces stand edge-on to the camera):
    /// the floor just left of it goes darker with occlusion, as it does ray-traced, while the
    /// floor far from it and the block's open top keep their plain light (within 1%; measured
    /// unchanged), so occlusion doesn't bleed across the block's edge.
    @Test func theFloorBesideAWallGoesDarkAndOpenFacesDoNot() throws {
        let renderer = try FrameRenderer()
        let blockOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let block = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: blockOutline, thickness: 1)),
                             transform: translation(0, 0, 0.5), material: Self.matteWhite)
        let items = [try floorItem(Self.matteWhite, renderer), block]
        let plain = try render(items, .studio, renderer)
        let occluded = try render(items, .studioWithOcclusion, renderer)
        let traced = try render(items, .rayTraced(samplesPerPixel: 64), renderer)
        // Columns 58..<63: the floor 0.2 to 1.3 mm from the wall; 4..<24: 8 to 12.5 mm away;
        // 72..<124: the block's top, 1.5 mm and more from its edge.
        let beside = 58..<63, far = 4..<24, top = 72..<124
        func ratio(_ image: OffscreenImage, _ columns: Range<Int>) -> Float {
            brightness(image, columns: columns) / brightness(plain, columns: columns)
        }
        // Measured: ray-traced 14% darker beside the wall, with occlusion 12% (SAO before step
        // 13b-2: 11%); at least half as much is asked, since occlusion seen from the image alone
        // is an estimate.
        #expect(ratio(traced, beside) < 0.9)       // the scene really has a shadow there
        #expect(1 - ratio(occluded, beside) > 0.5 * (1 - ratio(traced, beside)))
        #expect(abs(ratio(occluded, far) - 1) < 0.01)
        #expect(abs(ratio(occluded, top) - 1) < 0.01)
    }

    /// A thin plate (0.3 mm thick) held 0.3 mm above the floor over its right half, as the
    /// regulator's index stands over the balance cock: seen from above, the floor beside its edge
    /// reflects the open studio straight up, past the plate. Screen-space occlusion drew dark
    /// halos there (`docs/bugs.md`, step 13b-2), most on polished metal, whose look is nearly all
    /// reflection. The floor beside the edge may darken only about as much as ray-traced.
    /// Measured darker by: ray-traced 7%, 0% and 0.2% (matte, mirror, polished); SAO 19%, 13% and
    /// 25%; GTAO 7%, 0% and 0%.
    @Test(arguments: [matteWhite, mirror, polishedSteel])
    func aRaisedThinPlateLeavesNoHaloBesideIt(_ floor: Material) throws {
        let renderer = try FrameRenderer()
        let plateOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let plate = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: plateOutline, thickness: 0.3)),
                             transform: translation(0, 0, 0.45), material: Self.matteWhite)
        let items = [try floorItem(floor, renderer), plate]
        let plain = try render(items, .studio, renderer)
        let occluded = try render(items, .studioWithOcclusion, renderer)
        let traced = try render(items, .rayTraced(samplesPerPixel: 64), renderer)
        let beside = 58..<63
        func ratio(_ image: OffscreenImage) -> Float {
            brightness(image, columns: beside) / brightness(plain, columns: beside)
        }
        #expect(ratio(occluded) > ratio(traced) - 0.05)
    }

    static let polishedSteel = Material.metal(Material.steel, roughness: 0.2)

    /// A mirror floor seen from low on the left, a dark wall 3 mm high over its right half: the
    /// floor just left of the wall mirrors the wall's dark face, not the studio, so ray-traced it
    /// goes dark, and with occlusion it must too (the slice aimed along the reflection finds the
    /// wall above the mirror direction). Farther out, where the reflection passes over the wall,
    /// it keeps the studio's light. Without the reflection's slice this fails: the floor beside
    /// the wall keeps the studio's reflection.
    @Test func aMirrorDarkensWhereItReflectsAWall() throws {
        let renderer = try FrameRenderer()
        let camera = Camera(position: [-8, 0, 5], target: [-1, 0, 0], fieldOfView: .pi / 3, near: 0.1, far: 100)
        let wallOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let wall = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: wallOutline, thickness: 3)),
                            transform: translation(0, 0, 1.5), material: Material.dielectric([0.03, 0.03, 0.03], roughness: 1))
        let items = [try floorItem(Self.mirror, renderer), wall]
        func image(_ lighting: Lighting) throws -> OffscreenImage {
            try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                         width: Self.size.width, height: Self.size.height, lighting: lighting)
        }
        let plain = try image(.studio), occluded = try image(.studioWithOcclusion)
        let traced = try image(.rayTraced(samplesPerPixel: 64))
        // The floor 0.2 to 1.2 mm from the wall (its reflection meets the wall 0.4 to 0.9 mm up)
        // and 4 to 6 mm from it (the reflection clears the wall's top).
        let beside = floorPixels(camera, x: -1.2 ... -0.2), open = floorPixels(camera, x: -6 ... -4)
        func ratio(_ image: OffscreenImage, _ pixels: [SIMD2<Int>]) -> Float {
            brightness(image, pixels) / brightness(plain, pixels)
        }
        #expect(ratio(traced, beside) < 0.5)       // the wall really darkens the mirror there
        #expect(1 - ratio(occluded, beside) > 0.5 * (1 - ratio(traced, beside)))
        #expect(abs(ratio(occluded, open) - 1) < 0.02)
    }

    /// The pixels showing the floor (z = 0) between these x, within 1 mm of y = 0.
    private func floorPixels(_ camera: Camera, x: ClosedRange<Float>) -> [SIMD2<Int>] {
        let aspect = Float(Self.size.width) / Float(Self.size.height)
        let viewProjection = camera.projectionMatrix(aspectRatio: aspect) * camera.viewMatrix
        var pixels: Set<SIMD2<Int>> = []
        for i in 0...20 {
            for j in 0...10 {
                let point = SIMD4<Float>(x.lowerBound + (x.upperBound - x.lowerBound) * Float(i) / 20, -1 + Float(j) / 5, 0, 1)
                let clip = viewProjection * point
                let ndc = SIMD2(clip.x, clip.y) / clip.w
                let pixel = SIMD2(Int((ndc.x + 1) / 2 * Float(Self.size.width)),
                                  Int((1 - ndc.y) / 2 * Float(Self.size.height)))
                if pixel.x >= 0, pixel.y >= 0, pixel.x < Self.size.width, pixel.y < Self.size.height {
                    pixels.insert(pixel)
                }
            }
        }
        return Array(pixels)
    }

    /// Mean linear brightness of these pixels.
    private func brightness(_ image: OffscreenImage, _ pixels: [SIMD2<Int>]) -> Float {
        var sum = SIMD3<Float>.zero
        for p in pixels {
            let c = image.pixel(x: p.x, y: p.y)
            sum += Material.linear(fromSRGB: SIMD3(Float(c.red), Float(c.green), Float(c.blue)) / 255)
        }
        return simd_dot(sum / Float(pixels.count), [0.2126, 0.7152, 0.0722])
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

    /// Mean linear brightness of whole columns, top to bottom.
    private func brightness(_ image: OffscreenImage, columns: Range<Int>) -> Float {
        var sum = SIMD3<Float>.zero
        for y in 0..<Self.size.height {
            for x in columns {
                let p = image.pixel(x: x, y: y)
                sum += Material.linear(fromSRGB: SIMD3(Float(p.red), Float(p.green), Float(p.blue)) / 255)
            }
        }
        return simd_dot(sum / Float(Self.size.height * columns.count), [0.2126, 0.7152, 0.0722])
    }
}

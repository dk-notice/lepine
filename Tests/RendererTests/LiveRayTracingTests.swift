import Geometry
import Testing
import simd
@testable import Renderer

/// Ray tracing for the window (step 7b-2): one sample a pixel each frame, cleaned up from earlier
/// frames by temporal accumulation (the default) or MetalFX's denoiser, using motion vectors.
///
/// The scenes are seen straight down from 2 mm, as in `RayTracingTests`: 4 mm of floor fill the
/// image's 96 rows, so 1 mm is 24 pixels. Each runs `frames` frames through one `FrameHistory`,
/// as a window would, and looks at the last.
@Suite struct LiveRayTracingTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 128, height: 96)
    static let frames = 32

    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let gilt = Material.metal(Material.gold, roughness: 0.3)

    /// Where no ray can find a part, an accumulated frame is the studio light, grain-free from the
    /// very first frame: a lone floor matches the studio-lit one to within 2 levels (measured 1
    /// and 2). It doesn't check that the kernel's studio-only light matches the paths' estimate:
    /// a mismatch is corrected by the averaged difference itself and would cost only some lag
    /// (dropping the energy compensation from `studioOnlyLight` still passes, one-off, step 7b-2).
    /// Both without antialiasing: a jittered first frame and a supersampled still differ at the
    /// edges of the lamps' reflections, which isn't what this checks.
    @Test(arguments: [matteWhite, gilt])
    func accumulatedOpenFacesMatchTheStudioFromTheFirstFrame(_ material: Material) throws {
        let renderer = try FrameRenderer()
        let items = [try floor(material, renderer)]
        let studio = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                  width: Self.size.width, height: Self.size.height,
                                                  antialiasing: false)
        let first = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .live(.accumulation), antialiasing: false,
                                                 history: FrameHistory())
        #expect(largestDifference(first, studio) <= 2)
    }

    /// The floor under a roof, still (the roof is above the camera, out of view): its shadowed
    /// half is where single samples are grainy. Accumulated or denoised, the frame comes close to
    /// the 1024-sample still; shown raw, one sample a pixel is far from it (antialiasing leaves
    /// None raw: it is a debugging aid for seeing the grain). Measured mean
    /// differences (step 7d-1, accumulation antialiased): accumulation 3.0, MetalFX 4.1, raw 71.4: what is left after 32 frames of
    /// one sample each is grain, not error. With the lamps' shadow rays (step 13a): 3.3, 1.6 and
    /// 59.9, the raw frames less grainy (the bar for them lowered from 60 to 50, owner, 2026-12-07).
    @Test(arguments: [LiveDenoiser.accumulation, .metalFX])
    func shadowsComeCloseToTheManySampleStill(_ denoiser: LiveDenoiser) throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floor(Self.matteWhite, renderer), roof]
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let cleaned = try renderLive(renderer, denoiser) { _ in items }
        let raw = try renderLive(renderer, .none) { _ in items }
        let cleanedDifference = meanDifference(cleaned, still)
        let rawDifference = meanDifference(raw, still)
        #expect(cleanedDifference < 6, "\(denoiser): \(cleanedDifference) levels from the still")
        #expect(rawDifference > 50, "raw: \(rawDifference) levels from the still")
    }

    /// The floor and the roof over half of it slide together at 1.2 pixels a frame, so the
    /// shadow's edge crosses the image with the floor. The accumulated frame must keep the edge
    /// where it is: the motion vectors say where each floor pixel's history is. Compared with the
    /// 1024-sample still at the last position. Measured mean difference: 2.5 (step 7d-1, antialiased, and step 13a; 4.3
    /// before); with the motion vectors forced to zero, 14.5 (one-off, step 7b-2).
    @Test func aMovingShadowLeavesNoTrail() throws {
        let renderer = try FrameRenderer()
        let floorMesh = try renderer.upload(Extrusion.mesh(
            of: Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]]), thickness: 1))
        let roofMesh = try renderer.upload(Extrusion.mesh(
            of: Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]]), thickness: 0.5))
        let step: Float = 0.05  // mm a frame: 1.2 pixels
        func items(_ frame: Int) -> [DrawItem] {
            let x = Float(frame - Self.frames + 1) * step
            return [DrawItem(mesh: floorMesh, transform: translation(x, 0, -0.5), material: Self.matteWhite),
                    DrawItem(mesh: roofMesh, transform: translation(x, 0, 3.25), material: Self.matteWhite)]
        }
        let accumulated = try renderLive(renderer, .accumulation, items)
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items(Self.frames - 1)),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        #expect(meanDifference(accumulated, still) < 6)
    }

    /// The background around the movement keeps its color through MetalFX, which carries it as
    /// light (`FrameRenderer.backgroundLight`): every corner within 1 of `backgroundSRGB`.
    /// Accumulation leaves it to the tone-mapping pass, so it is exact there too.
    @Test(arguments: [LiveDenoiser.metalFX, .accumulation])
    func backgroundKeepsItsColor(_ denoiser: LiveDenoiser) throws {
        let renderer = try FrameRenderer()
        let items = [DrawItem(mesh: try blockMesh(renderer), transform: translation(0, 0, 0.5), material: Self.gilt)]
        let image = try renderLive(renderer, denoiser) { _ in items }
        let background = FrameRenderer.backgroundSRGB
        for (x, y) in [(0, 0), (Self.size.width - 1, 0), (0, Self.size.height - 1),
                       (Self.size.width - 1, Self.size.height - 1)] {
            let p = image.pixel(x: x, y: y)
            #expect(abs(Int(p.red) - Int(background.red)) <= 1)
            #expect(abs(Int(p.green) - Int(background.green)) <= 1)
            #expect(abs(Int(p.blue) - Int(background.blue)) <= 1)
        }
    }

    /// The history starts again after a frame lit another way, when the denoiser changes (each
    /// keeps its own past), when antialiasing is switched, or after a still, rather than take
    /// something else for the last frame.
    @Test func historyStartsAgainAfterAChange() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [try floor(Self.matteWhite, renderer)])
        let size = SIMD2(Self.size.width, Self.size.height)
        let history = FrameHistory()
        func render(_ lighting: Lighting, antialiasing: Bool = true) throws {
            _ = try renderer.renderOffscreen(scene, width: size.x, height: size.y, lighting: lighting,
                                             antialiasing: antialiasing, history: history)
        }
        func previous(_ lighting: Lighting, antialiased: Bool = true) -> Bool {
            history.previousFrame(size: size, identities: [0], lighting: lighting, antialiased: antialiased) != nil
        }
        try render(.live(.accumulation))
        #expect(previous(.live(.accumulation)))
        #expect(!previous(.live(.metalFX)))
        #expect(!previous(.live(.accumulation), antialiased: false))
        try render(.studio)
        #expect(!previous(.live(.accumulation)))
        #expect(previous(.studio))
        try render(.studio, antialiasing: false)
        #expect(!previous(.studio))
        try render(.rayTraced(samplesPerPixel: 1))
        #expect(!previous(.studio, antialiased: false))
    }

    /// After a resize, MetalFX's denoiser (120 ms or more to make) is made again only once the
    /// size has held for `settleFrames` frames; until then there is none and frames show raw.
    /// The first one is made at once.
    @Test func metalFXWaitsForTheSizeToSettle() throws {
        let device = try FrameRenderer().device
        let history = FrameHistory()
        #expect(try history.metalFX(width: 64, height: 48, device: device) != nil)
        for _ in 1..<FrameHistory.settleFrames {
            #expect(try history.metalFX(width: 80, height: 48, device: device) == nil)
        }
        #expect(try history.metalFX(width: 80, height: 48, device: device)?.width == 80)
    }

    /// MetalFX's camera jitter covers each pixel evenly: every offset within ±0.5, and over a
    /// cycle they average out near the pixel's center.
    @Test func jitterStaysInsideThePixelAndAveragesToItsCenter() {
        var sum = SIMD2<Float>.zero
        for i in 1...Int(FrameHistory.jitterCycle) {
            let point = SIMD2(FrameHistory.halton(i, base: 2), FrameHistory.halton(i, base: 3)) - 0.5
            #expect(abs(point.x) <= 0.5 && abs(point.y) <= 0.5)
            sum += point
        }
        let mean = sum / Float(FrameHistory.jitterCycle)
        #expect(abs(mean.x) < 0.05 && abs(mean.y) < 0.05)
    }

    /// More paths a pixel each frame (the control channel's `samples`, step 11b) make a raw frame
    /// less grainy: the shadowed floor's single frame comes closer to the 1024-sample still at 4
    /// than at 1. Raw, so the accumulation doesn't hide the difference.
    @Test func moreSamplesAFrameMakeLessGrain() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floor(Self.matteWhite, renderer), roof]
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let one = try renderLive(renderer, .none, samplesPerPixel: 1) { _ in items }
        let four = try renderLive(renderer, .none, samplesPerPixel: 4) { _ in items }
        #expect(meanDifference(four, still) < meanDifference(one, still) * 0.75)
    }

    // MARK: - Long averaging (step 14b-2)

    /// Frames for the long-averaging tests: the 128 frames a still pixel waits
    /// (`TemporalAccumulation.settleFrames`) and as many again.
    static let longRun = 2 * Int(TemporalAccumulation.settleFrames)

    /// Still parts under a still camera keep averaging past 32 frames: the shadowed floor of
    /// `shadowsComeCloseToTheManySampleStill` comes closer to the 1024-sample still after
    /// `longRun` frames than after 32.
    @Test func stillShadowsKeepSharpeningPastThirtyTwoFrames() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floor(Self.matteWhite, renderer), roof]
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let short = try renderLive(renderer, .accumulation) { _ in items }
        let long = try renderLive(renderer, .accumulation, frames: Self.longRun) { _ in items }
        let shortDifference = meanDifference(short, still), longDifference = meanDifference(long, still)
        #expect(longDifference < shortDifference * 0.75, "\(shortDifference) after 32 frames, \(longDifference) after \(Self.longRun)")
    }

    /// The roof over half the floor (above the camera, out of view) stands still while the
    /// floor settles into long averaging, then turns half a turn about the view's axis in 32
    /// frames, its shadow sweeping to the floor's other half. A 32-frame mean lags such a sweep
    /// (about 40 levels from the still of the last pose), but the last frame must lag no more
    /// than with long averaging off: the floor's paths cross the roof's cylinder
    /// (`SweptCylinder`), so they drop back to 32 frames at once and the old shadow fades as fast
    /// as before step 14b-2.
    @Test func aTurningPartsShadowFadesAsFastAfterLongAveraging() throws {
        let renderer = try FrameRenderer()
        let roof = try renderer.upload(Extrusion.mesh(of: Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]]),
                                                      thickness: 0.5))
        let floorItem = try floor(Self.matteWhite, renderer)
        let turnFrom = Self.longRun
        let turns = Self.frames
        func items(_ frame: Int) -> [DrawItem] {
            let angle = Float(min(max(frame - turnFrom + 1, 0), turns)) * .pi / Float(turns)
            var m = simd_float4x4(simd_quatf(angle: angle, axis: [0, 0, 1]))
            m.columns.3 = SIMD4(0, 0, 3.25, 1)
            return [floorItem, DrawItem(mesh: roof, transform: m, material: Self.matteWhite)]
        }
        let last = turnFrom + turns
        let long = try renderLive(renderer, .accumulation, frames: last) { items($0) }
        let short = try renderLive(renderer, .accumulation, frames: last, averagesLong: false) { items($0) }
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items(last - 1)),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let longDifference = meanDifference(long, still), shortDifference = meanDifference(short, still)
        #expect(longDifference < shortDifference + 1, "\(longDifference) with long averaging, \(shortDifference) without")
    }

    /// The camera slides over the shadowed floor of `stillShadowsKeepSharpeningPastThirtyTwoFrames`
    /// (a quarter pixel a frame). Moving the camera keeps every pixel to 32 frames, because a
    /// reflection slides with the view and a long mean would smear it: after `longRun` frames the
    /// shadow's grain is what it is with long averaging off, not the still camera's lower grain.
    /// (Checked this way because the reflections' smear is hard to show in a small scene: with
    /// the rule taken out, a block's reflection on a polished floor, the camera circling it,
    /// came out the same.)
    @Test func aMovingCameraKeepsTheHistoryShort() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floor(Self.matteWhite, renderer), roof]
        func sliding(_ k: Int) -> Camera {
            let x = Float(k - Self.longRun + 1) * 0.01  // mm a frame: a quarter pixel
            return Camera(position: [x, 0, 2], target: [x, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
        }
        let long = try renderLive(renderer, .accumulation, frames: Self.longRun, cameras: sliding) { _ in items }
        let short = try renderLive(renderer, .accumulation, frames: Self.longRun, cameras: sliding,
                                   averagesLong: false) { _ in items }
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let longDifference = meanDifference(long, still), shortDifference = meanDifference(short, still)
        #expect(abs(longDifference - shortDifference) < 0.5, "\(longDifference) with long averaging, \(shortDifference) without")
    }

    /// The roof over the shadowed floor of `stillShadowsKeepSharpeningPastThirtyTwoFrames` changes
    /// its material every frame (roughness 1 and 0.99, too close to see), as Movement → Finishes
    /// changes a part's. A new material keeps every pixel to 32 frames, since what a part reflects
    /// and how may have changed: after `longRun` frames the shadow's grain is what it is with long
    /// averaging off.
    @Test func aChangedMaterialKeepsTheHistoryShort() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roofMesh = try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5))
        let floorItem = try floor(Self.matteWhite, renderer)
        func items(_ k: Int) -> [DrawItem] {
            [floorItem, DrawItem(mesh: roofMesh, transform: translation(0, 0, 3.25),
                                 material: .dielectric([0.8, 0.8, 0.8], roughness: k % 2 == 0 ? 1 : 0.99))]
        }
        let long = try renderLive(renderer, .accumulation, frames: Self.longRun, items)
        let short = try renderLive(renderer, .accumulation, frames: Self.longRun, averagesLong: false, items)
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items(Self.longRun - 1)),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let longDifference = meanDifference(long, still), shortDifference = meanDifference(short, still)
        #expect(abs(longDifference - shortDifference) < 0.5, "\(longDifference) with long averaging, \(shortDifference) without")
    }

    /// The studio turns every frame (0 and 0.0001 rad about the movement's axis, too little to
    /// see), as Lighting → Moving Light turns it (step 15). A turning studio moves every shadow
    /// and reflection, so it keeps every pixel to 32 frames: after `longRun` frames the roof's
    /// shadow on the floor of `stillShadowsKeepSharpeningPastThirtyTwoFrames` is as grainy as
    /// with long averaging off.
    @Test func aTurningLightKeepsTheHistoryShort() throws {
        let renderer = try FrameRenderer()
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        let items = [try floor(Self.matteWhite, renderer), roof]
        let turning: (Int) -> Float = { $0 % 2 == 0 ? 0 : 0.0001 }
        let long = try renderLive(renderer, .accumulation, frames: Self.longRun, lightTurns: turning) { _ in items }
        let short = try renderLive(renderer, .accumulation, frames: Self.longRun, averagesLong: false,
                                   lightTurns: turning) { _ in items }
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let longDifference = meanDifference(long, still), shortDifference = meanDifference(short, still)
        #expect(abs(longDifference - shortDifference) < 0.5, "\(longDifference) with long averaging, \(shortDifference) without")
    }

    // MARK: - Scenes and measurements

    /// Runs `frames` live frames through one history, frame k showing `items(k)` from
    /// `cameras(k)` (or `camera`) with the studio turned `lightTurns(k)` (or 0); returns the last.
    private func renderLive(_ renderer: FrameRenderer, _ denoiser: LiveDenoiser, samplesPerPixel: Int = 1,
                            frames: Int = Self.frames, cameras: ((Int) -> Camera)? = nil, averagesLong: Bool = true,
                            lightTurns: ((Int) -> Float)? = nil,
                            _ items: (Int) -> [DrawItem]) throws -> OffscreenImage {
        let history = FrameHistory()
        history.averagesLong = averagesLong
        var last: OffscreenImage?
        for k in 0..<frames {
            last = try renderer.renderOffscreen(RenderScene(camera: cameras?(k) ?? camera, items: items(k),
                                                            lightTurn: lightTurns?(k) ?? 0),
                                                width: Self.size.width, height: Self.size.height,
                                                lighting: .live(denoiser), history: history,
                                                liveSamplesPerPixel: samplesPerPixel)
        }
        return last!
    }

    /// Mean difference per channel, in 8-bit sRGB levels.
    private func meanDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Double {
        var sum = 0
        for i in 0..<(a.width * a.height) {
            for c in 0..<3 { sum += abs(Int(a.bgraBytes[i * 4 + c]) - Int(b.bgraBytes[i * 4 + c])) }
        }
        return Double(sum) / Double(a.width * a.height * 3)
    }

    private func largestDifference(_ a: OffscreenImage, _ b: OffscreenImage) -> Int {
        zip(a.bgraBytes, b.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }

    /// A 2 × 1.5 mm block 1 mm thick, its top at z = 1 when placed at height 0.5.
    private func blockMesh(_ renderer: FrameRenderer) throws -> MeshHandle {
        let outline = Outline(outer: [[-1, -0.75], [1, -0.75], [1, 0.75], [-1, 0.75]])
        return try renderer.upload(Extrusion.mesh(of: outline, thickness: 1))
    }

    /// A 40 mm square floor, its top face at z = 0.
    private func floor(_ material: Material, _ renderer: FrameRenderer) throws -> DrawItem {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                        transform: translation(0, 0, -0.5), material: material)
    }

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }
}

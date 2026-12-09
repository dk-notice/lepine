import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Ray-traced window frames traced smaller than the window and enlarged by MetalFX's temporal
/// scaler (step 14a, dynamic resolution; `TemporalScaler`). The scenes are `LiveRayTracingTests`'
/// (seen straight down from 2 mm), at twice the size so a third of it is still a picture.
@Suite struct ScaledRayTracingTests {
    let camera = Camera(position: [0, 0, 2], target: [0, 0, 0], fieldOfView: .pi / 2, near: 0.1, far: 100)
    static let size = (width: 256, height: 192)
    static let frames = 32
    static let matteWhite = Material.dielectric([0.8, 0.8, 0.8], roughness: 1)
    static let gilt = Material.metal(Material.gold, roughness: 0.3)

    /// The traced size is rounded up, so MetalFX never enlarges by more than it allows, and a
    /// scale under a third is taken as a third.
    @Test func tracedSizeNeverAsksForMoreThanMetalFXAllows() {
        for (width, height) in [(4112, 2580), (6144, 3456), (1281, 799), (3, 2)] {
            for scale in [1.0, 0.9, 0.5, 1.0 / 3, 0.2] {
                let traced = FrameRenderer.tracedSize(width: width, height: height, scale: scale)
                #expect(traced.x >= 1 && traced.y >= 1)
                #expect(Float(width) / Float(traced.x) <= TemporalScaler.largestScale)
                #expect(Float(height) / Float(traced.y) <= TemporalScaler.largestScale)
                #expect(traced.x <= width && traced.y <= height)
            }
        }
        #expect(FrameRenderer.tracedSize(width: 4112, height: 2580, scale: 0.5) == SIMD2(2056, 1290))
    }

    /// A shadowed floor and a gilt block's edges, still, after 32 frames, against the
    /// 1024-sample still: traced at a half and a third and enlarged, the frame comes about as close
    /// to it as one traced at full size. What is left is grain (the block's rough gilt reflects the
    /// roof's edge), which the scaler doesn't remove but enlarges into blotches; the edges stay
    /// clean. Measured (step 14a): full size 6.0 levels from the still, a half 6.8, a third 7.2.
    @Test(arguments: [0.5, 1.0 / 3])
    func aScaledFrameComesAsCloseToTheStillAsAFullSizeOne(_ scale: Double) throws {
        let renderer = try FrameRenderer()
        let items = try shadowedFloorAndBlock(renderer)
        let still = try renderer.renderOffscreen(RenderScene(camera: camera, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let full = meanDifference(try renderLive(renderer, scale: 1) { _ in items }, still)
        let scaled = meanDifference(try renderLive(renderer, scale: scale) { _ in items }, still)
        #expect(scaled < full + 2, "scaled \(scaled), full size \(full) levels from the still")
    }

    /// The background keeps its exact color through the scaler, which has no "nothing here"
    /// marker: the accumulation writes the background's light into uncovered pixels.
    @Test func backgroundKeepsItsColor() throws {
        let renderer = try FrameRenderer()
        let items = try shadowedFloorAndBlock(renderer, withFloor: false)
        let image = try renderLive(renderer, scale: 0.5) { _ in items }
        let background = FrameRenderer.backgroundSRGB
        for (x, y) in [(0, 0), (Self.size.width - 1, 0), (0, Self.size.height - 1),
                       (Self.size.width - 1, Self.size.height - 1)] {
            let p = image.pixel(x: x, y: y)
            #expect(abs(Int(p.red) - Int(background.red)) <= 1)
            #expect(abs(Int(p.green) - Int(background.green)) <= 1)
            #expect(abs(Int(p.blue) - Int(background.blue)) <= 1)
        }
    }

    /// A new scale starts the history afresh: the accumulation's past is at the old traced size.
    @Test func aNewScaleStartsTheHistoryAgain() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: try shadowedFloorAndBlock(renderer))
        let history = FrameHistory()
        let identities = scene.items.map(\.identity)
        func render(_ scale: Double) throws {
            _ = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                             lighting: .live(.accumulation), history: history, liveScale: scale)
        }
        func previous(_ scale: Double) -> Bool {
            let traced = FrameRenderer.tracedSize(width: Self.size.width, height: Self.size.height, scale: scale)
            return history.previousFrame(size: scale < 1 ? traced : SIMD2(Self.size.width, Self.size.height),
                                         identities: identities, lighting: .live(.accumulation),
                                         antialiased: true) != nil
        }
        try render(0.5)
        #expect(previous(0.5))
        #expect(!previous(1))
        try render(1)
        #expect(previous(1))
        #expect(!previous(0.5))
    }

    /// With depth of field the scaled frame's depths are enlarged to the window's size: the
    /// frame comes about as close to the blurred still as a full-size one. Measured (step 14a): full
    /// size 3.3 levels, a half 5.0.
    @Test func depthOfFieldWorksOnAScaledFrame() throws {
        let renderer = try FrameRenderer()
        let items = try shadowedFloorAndBlock(renderer)
        var lens = camera
        lens.fNumber = 4
        let still = try renderer.renderOffscreen(RenderScene(camera: lens, items: items),
                                                 width: Self.size.width, height: Self.size.height,
                                                 lighting: .rayTraced(samplesPerPixel: 1024))
        let full = meanDifference(try renderLive(renderer, scale: 1, camera: lens) { _ in items }, still)
        let scaled = meanDifference(try renderLive(renderer, scale: 0.5, camera: lens) { _ in items }, still)
        #expect(scaled < full + 2, "scaled \(scaled), full size \(full) levels from the still")
    }

    /// A window makes a new scaler off the frame (making one took 145 ms, over a second the first
    /// time): until it is ready, none (full size), then the last one while the next is made.
    @Test func aWindowMakesItsScalersInTheBackground() throws {
        let device = try FrameRenderer().device
        let history = FrameHistory()
        history.makesScalersInBackground = true
        let output = SIMD2(256, 192)
        func waitFor(_ input: SIMD2<Int>) throws -> TemporalScaler? {
            for _ in 0..<500 {
                if let scaler = try history.scaler(input: input, output: output, device: device),
                   scaler.fits(input: input, output: output) { return scaler }
                Thread.sleep(forTimeInterval: 0.01)
            }
            return nil
        }
        #expect(try history.scaler(input: SIMD2(128, 96), output: output, device: device) == nil)
        let half = try #require(try waitFor(SIMD2(128, 96)))
        // Asked for a third: the half-size one meanwhile.
        let meanwhile = try history.scaler(input: SIMD2(86, 64), output: output, device: device)
        #expect(meanwhile === half)
        #expect(try waitFor(SIMD2(86, 64)) != nil)
    }

    /// After a frame fails on the GPU the next starts with a new scaler and no past: the window
    /// once aborted in MetalFX's scaler right after a failed frame (`FrameHistory.startAfreshIfAFrameFailed`).
    @Test func aFailedFrameGetsAFreshScaler() throws {
        let device = try FrameRenderer().device
        let history = FrameHistory()
        let (input, output) = (SIMD2(128, 96), SIMD2(256, 192))
        let before = try #require(try history.scaler(input: input, output: output, device: device))
        history.record(viewProjection: matrix_identity_float4x4, transforms: [], meshes: [], materials: [],
                       lightTurn: 0, identities: [], size: input, lighting: .live(.accumulation), antialiased: true)
        history.startAfreshIfAFrameFailed()
        #expect(try history.scaler(input: input, output: output, device: device) === before,
                "no failure: the same scaler")

        history.gpuFailure.record()
        history.startAfreshIfAFrameFailed()
        #expect(try history.scaler(input: input, output: output, device: device) !== before)
        #expect(history.previousFrame(size: input, identities: [], lighting: .live(.accumulation),
                                      antialiased: true) == nil)
    }

    // MARK: - Scenes and measurements

    /// The floor under a roof over half of it (the roof above the camera, out of view), and a
    /// 2 × 1.5 mm gilt block on it.
    private func shadowedFloorAndBlock(_ renderer: FrameRenderer, withFloor: Bool = true) throws -> [DrawItem] {
        let square = Outline(outer: [[-20, -20], [20, -20], [20, 20], [-20, 20]])
        let roofOutline = Outline(outer: [[0, -20], [20, -20], [20, 20], [0, 20]])
        let blockOutline = Outline(outer: [[-1, -0.75], [1, -0.75], [1, 0.75], [-1, 0.75]])
        let block = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: blockOutline, thickness: 1)),
                             transform: translation(-0.3, 0.2, 0.5), material: Self.gilt)
        guard withFloor else { return [block] }
        let floor = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: square, thickness: 1)),
                             transform: translation(0, 0, -0.5), material: Self.matteWhite)
        let roof = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: roofOutline, thickness: 0.5)),
                            transform: translation(0, 0, 3.25), material: Self.matteWhite)
        return [floor, roof, block]
    }

    /// Runs `frames` live frames (accumulation) through one history at `scale`; returns the last.
    private func renderLive(_ renderer: FrameRenderer, scale: Double, camera: Camera? = nil,
                            _ items: (Int) -> [DrawItem]) throws -> OffscreenImage {
        let history = FrameHistory()
        var last: OffscreenImage?
        for k in 0..<Self.frames {
            last = try renderer.renderOffscreen(RenderScene(camera: camera ?? self.camera, items: items(k)),
                                                width: Self.size.width, height: Self.size.height,
                                                lighting: .live(.accumulation), history: history, liveScale: scale)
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

    private func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(x, y, z, 1)
        return m
    }
}

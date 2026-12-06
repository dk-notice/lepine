import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Antialiasing (step 7d-1): supersampled stills, temporal antialiasing in window frames, and
/// geometric specular antialiasing.
///
/// The edge scenes show a gray slab, turned 20° so its edges cross the pixel rows at a slant (the
/// stair steps antialiasing must smooth), against the background, seen straight down from 20 mm
/// through a narrow lens: 4 mm of slab fill the image's 96 rows, so 1 mm is 24 pixels, and its thin
/// sides hardly show. The truth to compare with is the same scene drawn without antialiasing at
/// four times the size and averaged over each 4 × 4 block of pixels, in linear light.
@Suite struct AntialiasingTests {
    let camera = Camera(position: [0, 0, 20], target: [0, 0, 0], fieldOfView: 2 * atan(0.1), near: 1, far: 100)
    static let size = (width: 128, height: 96)
    static let frames = 32
    /// Mid-gray and matte, so the slab's light stays below the tone curve's shoulder.
    static let gray = Material.dielectric([0.3, 0.3, 0.3], roughness: 1)

    /// A still, supersampled, comes close to the truth at the slab's edges; drawn without
    /// antialiasing it is far from it.
    @Test func aStillsEdgesComeCloseToTheTruth() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [try slab(renderer, at: .zero)])
        let truth = try reference(renderer, scene)
        let smooth = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height)
        let jagged = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                  antialiasing: false)
        let (smoothError, jaggedError) = (edgeError(smooth, truth), edgeError(jagged, truth))
        #expect(smoothError < 0.25 * jaggedError, "supersampled \(smoothError), jagged \(jaggedError)")
    }

    /// A ray-traced still, supersampled by batches, likewise.
    @Test func aRayTracedStillsEdgesComeCloseToTheTruth() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [try slab(renderer, at: .zero)])
        let truth = try reference(renderer, scene)
        let lighting = Lighting.rayTraced(samplesPerPixel: 16)
        let smooth = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                  lighting: lighting)
        let jagged = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                  lighting: lighting, antialiasing: false)
        let (smoothError, jaggedError) = (edgeError(smooth, truth), edgeError(jagged, truth))
        #expect(smoothError < 0.25 * jaggedError, "supersampled \(smoothError), jagged \(jaggedError)")
    }

    /// Window frames of a still scene, antialiased over time, come close to the truth after
    /// `frames` frames, studio-lit, with ambient occlusion or ray-traced with accumulation; without antialiasing
    /// they are as jagged as a plain still.
    @Test(arguments: [Lighting.studio, .studioWithOcclusion, .live(.accumulation)])
    func windowFramesSmoothTheEdges(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [try slab(renderer, at: .zero)])
        let truth = try reference(renderer, scene)
        let smooth = try renderWindow(renderer, lighting) { _ in scene }
        let jagged = try renderWindow(renderer, lighting, antialiasing: false) { _ in scene }
        let (smoothError, jaggedError) = (edgeError(smooth, truth), edgeError(jagged, truth))
        #expect(smoothError < 0.4 * jaggedError, "antialiased \(smoothError), jagged \(jaggedError)")
    }

    /// The slab slides 1.5 pixels a frame. The antialiased frame must keep the slab where it is now,
    /// with nothing left behind it: the motion vectors say where each pixel's history is, and the
    /// clip throws out history that shows the slab where the background is now. A moving edge is
    /// softened over about a pixel (the history is read between pixels every frame), so only
    /// pixels more than 2 pixels behind the edge are checked, and the edge is compared with the
    /// jagged frame drawn without antialiasing.
    @Test(arguments: [Lighting.studio, .live(.accumulation)])
    func aMovingSlabLeavesNoTrail(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        let step: Float = 1.5 / 24  // mm a frame: 1.5 pixels
        func scene(_ k: Int) throws -> RenderScene {
            RenderScene(camera: camera, items: [try slab(renderer, at: SIMD2(Float(k - Self.frames + 1) * step, 0))])
        }
        let image = try renderWindow(renderer, lighting) { try scene($0) }
        let jagged = try renderWindow(renderer, lighting, antialiasing: false) { try scene($0) }
        let truth = try reference(renderer, try scene(Self.frames - 1))
        let (error, jaggedError) = (edgeError(image, truth), edgeError(jagged, truth))
        // Behind the slab (it moves towards +x, right in the image): pixels it covered 8 frames
        // ago (12 pixels to the left of where it is now) that are background now, with the 2 pixels
        // to their right background too.
        let background = Int(FrameRenderer.backgroundSRGB.red)
        func isBackground(_ x: Int, _ y: Int) -> Bool { abs(Int(truth.pixel(x: x, y: y).red) - background) <= 1 }
        var trail = 0
        for y in 0..<Self.size.height {
            for x in 0..<(Self.size.width - 12) where isBackground(x, y) && isBackground(x + 1, y)
                && isBackground(x + 2, y) && !isBackground(x + 12, y) {
                trail = max(trail, abs(Int(image.pixel(x: x, y: y).red) - background))
            }
        }
        #expect(error < 0.6 * jaggedError, "edge error \(error), jagged \(jaggedError)")
        #expect(trail <= 2, "largest difference from the background behind the slab: \(trail)")
    }

    /// Geometric specular antialiasing widens highlights on curved faces in both lightings alike:
    /// the ray-traced surface pass stores the widened roughness, which the tracing reads. A
    /// polished steel cylinder lying across the view (convex, so it can't reflect or shadow
    /// itself) is the same ray-traced and studio-lit.
    @Test func curvedPolishedPartsMatchTheStudio() throws {
        let renderer = try FrameRenderer()
        let circle = Outline(outer: (0..<96).map { k in
            let a = Double(k) * 2 * .pi / 96
            return SIMD2(0.6 * cos(a), 0.6 * sin(a))
        })
        // Its axis along x: the extrusion's z turned onto x.
        let turn = simd_float4x4(simd_quatf(angle: .pi / 2, axis: [0, 1, 0]))
        let item = DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: circle, thickness: 3)), transform: turn,
                            material: .metal(Material.steel, roughness: 0.1))
        let scene = RenderScene(camera: camera, items: [item])
        let studio = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height)
        let traced = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                  lighting: .rayTraced(samplesPerPixel: 16))
        let largest = zip(studio.bgraBytes, traced.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(largest <= 2, "largest difference \(largest)")
    }

    /// The still points spread over the pixel: each within ±0.5, averaging near the center; a
    /// single point is the center itself.
    @Test func stillPointsCoverThePixel() {
        let n = Supersampling.stillPoints
        let points = (0..<n).map { Supersampling.offset($0, of: n) }
        #expect(points.allSatisfy { abs($0.x) <= 0.5 && abs($0.y) <= 0.5 })
        let mean = points.reduce(.zero, +) / Float(n)
        #expect(abs(mean.x) < 0.05 && abs(mean.y) < 0.05)
        #expect(Set(points.map { [$0.x, $0.y] }).count == n)
        #expect(Supersampling.offset(0, of: 1) == .zero)
    }

    // MARK: - Scenes and measurements

    /// A 2 × 1.5 mm slab 0.1 mm thick, its top at z = 0, turned 20° and moved by `offset` (mm).
    private func slab(_ renderer: FrameRenderer, at offset: SIMD2<Float>) throws -> DrawItem {
        let outline = Outline(outer: [[-1, -0.75], [1, -0.75], [1, 0.75], [-1, 0.75]])
        var place = simd_float4x4(simd_quatf(angle: 20 * .pi / 180, axis: [0, 0, 1]))
        place.columns.3 = SIMD4(offset.x, offset.y, -0.05, 1)
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: outline, thickness: 0.1)), transform: place,
                        material: Self.gray)
    }

    /// Runs `frames` window frames through one history, frame k showing `scene(k)`; returns the last.
    private func renderWindow(_ renderer: FrameRenderer, _ lighting: Lighting, antialiasing: Bool = true,
                              _ scene: (Int) throws -> RenderScene) throws -> OffscreenImage {
        let history = FrameHistory()
        var last: OffscreenImage?
        for k in 0..<Self.frames {
            last = try renderer.renderOffscreen(try scene(k), width: Self.size.width, height: Self.size.height,
                                                lighting: lighting, antialiasing: antialiasing, history: history)
        }
        return last!
    }

    /// The truth: drawn studio-lit without antialiasing at 4 × the size, each 4 × 4 block averaged
    /// in linear light (the light itself, not its sRGB code, adds up across a pixel).
    private func reference(_ renderer: FrameRenderer, _ scene: RenderScene) throws -> OffscreenImage {
        let (w, h) = Self.size
        let big = try renderer.renderOffscreen(scene, width: 4 * w, height: 4 * h, antialiasing: false)
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                for c in 0..<3 {
                    var sum = 0.0
                    for dy in 0..<4 {
                        for dx in 0..<4 {
                            sum += linear(big.bgraBytes[((4 * y + dy) * 4 * w + 4 * x + dx) * 4 + c])
                        }
                    }
                    bytes[(y * w + x) * 4 + c] = srgb(sum / 16)
                }
            }
        }
        return OffscreenImage(width: w, height: h, bgraBytes: bytes)
    }

    /// Mean difference from `truth` over the edge pixels (those the truth shows neither as
    /// background nor as slab), in 8-bit sRGB levels of the red channel.
    private func edgeError(_ image: OffscreenImage, _ truth: OffscreenImage) -> Double {
        let background = Int(FrameRenderer.backgroundSRGB.red)
        let slab = Int(truth.pixel(x: Self.size.width / 2, y: Self.size.height / 2).red)
        var sum = 0, count = 0
        for y in 0..<Self.size.height {
            for x in 0..<Self.size.width {
                let t = Int(truth.pixel(x: x, y: y).red)
                guard abs(t - background) > 3, abs(t - slab) > 3 else { continue }
                sum += abs(Int(image.pixel(x: x, y: y).red) - t)
                count += 1
            }
        }
        return Double(sum) / Double(max(count, 1))
    }

    private func linear(_ code: UInt8) -> Double { FrameRenderer.linear(fromSRGB: code) }

    private func srgb(_ value: Double) -> UInt8 {
        let c = value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055
        return UInt8((min(max(c, 0), 1) * 255).rounded())
    }
}

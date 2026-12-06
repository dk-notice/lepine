import Geometry
import Testing
import simd
@testable import Renderer

/// The materials and the studio light (step 7a): what a viewer would notice going wrong if the
/// prefiltering, the material model or the studio image broke.
@Suite struct MaterialTests {
    /// Looking straight down -Z at a slab that fills most of the frame.
    let camera = Camera(position: [0, 0, 10], target: [0, 0, 0], fieldOfView: .pi / 4, near: 1, far: 100)
    static let size = (width: 128, height: 96)

    /// A smooth metal mirrors the studio's detail; a rough one blurs it, so its brightness
    /// varies far less across the same slab.
    @Test func roughSurfaceBlursTheStudio() throws {
        let renderer = try FrameRenderer()
        let smooth = try luminances(of: .metal(Material.steel, roughness: 0.05), renderer)
        let rough = try luminances(of: .metal(Material.steel, roughness: 0.8), renderer)
        #expect(spread(rough) < spread(smooth) / 3)
    }

    /// A gold mirror colors what it reflects (more red than blue); a black, glossy non-metal
    /// reflects the studio in its own colors.
    @Test func metalTintsItsReflectionsButANonMetalDoesNot() throws {
        let renderer = try FrameRenderer()
        let gold = try meanColor(of: .metal(Material.gold, roughness: 0.2), renderer)
        let glossyBlack = try meanColor(of: .dielectric([0, 0, 0], roughness: 0.2), renderer)
        let goldBlueOverRed = gold.z / gold.x
        let blackBlueOverRed = glossyBlack.z / glossyBlack.x
        #expect(goldBlueOverRed < 0.6 * blackBlueOverRed)
        #expect(blackBlueOverRed > 0.8)
    }

    /// The nine spherical-harmonic terms give, for any facing, about the light a matte surface
    /// gets: compared with summing the studio's pixels directly, for the six axis directions.
    /// Fails if the terms' weights or their directions are wrong. Nine terms smooth the light, so
    /// they are allowed 15% of the average.
    @Test func diffuseLightMatchesTheStudioSummedDirectly() throws {
        let (pixels, width, height) = try smallStudio()
        let terms = StudioEnvironment.irradianceTerms(pixels, width: width, height: height)
        let axes: [SIMD3<Double>] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
        var fromTerms: [Double] = [], direct: [Double] = []
        for n in axes {
            let t = terms.map { Double(simd_dot(SIMD3($0.x, $0.y, $0.z), [0.2126, 0.7152, 0.0722])) }
            fromTerms.append(t[0] + t[1] * n.y + t[2] * n.z + t[3] * n.x + t[4] * n.x * n.y + t[5] * n.y * n.z
                + t[6] * (3 * n.z * n.z - 1) + t[7] * n.x * n.z + t[8] * (n.x * n.x - n.y * n.y))
            var sum = 0.0
            for row in 0..<height {
                let theta = (Double(row) + 0.5) / Double(height) * .pi
                let solidAngle = (2 * .pi / Double(width)) * (.pi / Double(height)) * sin(theta)
                for column in 0..<width {
                    let phi = ((Double(column) + 0.5) / Double(width) - 0.5) * 2 * .pi
                    // As directionFromEquirect in EnvironmentMapping.h.
                    let d = SIMD3(sin(theta) * sin(phi), cos(theta), -sin(theta) * cos(phi))
                    let i = (row * width + column) * 4
                    let light = 0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2])
                    sum += light * max(simd_dot(n, d), 0) * solidAngle / .pi
                }
            }
            direct.append(sum)
        }
        let average = direct.reduce(0, +) / Double(direct.count)
        for (a, b) in zip(fromTerms, direct) {
            #expect(abs(a - b) < 0.15 * average)
        }
    }

    /// The image's top row is straight up: the studio's ceiling (dark) is at the top, its
    /// softboxes and backdrop near the horizon. Read upside down, the floor would light the
    /// parts from above.
    @Test func studioImageIsTheRightWayUp() throws {
        let image = try StudioEnvironment.studioImage.get()
        func meanBrightness(rows: Range<Int>) -> Float {
            var sum: Float = 0
            for row in rows {
                for column in stride(from: 0, to: image.width, by: 4) {
                    sum += image.pixels[(row * image.width + column) * 4 + 1]
                }
            }
            return sum / Float(rows.count * image.width / 4)
        }
        let eighth = image.height / 8
        #expect(meanBrightness(rows: 0..<eighth) < 0.2 * meanBrightness(rows: (2 * eighth)..<(4 * eighth)))
    }

    /// The studio at 128 × 64, every 16th pixel: enough for its broad light.
    private func smallStudio() throws -> (pixels: [Float], width: Int, height: Int) {
        let image = try StudioEnvironment.studioImage.get()
        let width = 128, height = 64
        var pixels: [Float] = []
        for row in 0..<height {
            for column in 0..<width {
                let i = ((row * image.height / height) * image.width + column * image.width / width) * 4
                pixels += image.pixels[i..<(i + 4)]
            }
        }
        return (pixels, width, height)
    }

    /// The studio keeps its real light levels: its lamps are far brighter than white paper (1),
    /// which an 8-bit or clipped decode would lose.
    @Test func studioImageKeepsItsBrightLamps() throws {
        let image = try StudioEnvironment.studioImage.get()
        #expect(image.width == 2 * image.height)
        #expect((image.pixels.max() ?? 0) > 50)
    }

    // MARK: - Rendering a slab

    /// A 6 mm square slab facing the camera, in `material`; the linear brightness of each pixel
    /// in the middle of the frame (all slab).
    private func luminances(of material: Material, _ renderer: FrameRenderer) throws -> [Float] {
        try middlePixels(of: material, renderer).map { simd_dot($0, [0.2126, 0.7152, 0.0722]) }
    }

    private func meanColor(of material: Material, _ renderer: FrameRenderer) throws -> SIMD3<Float> {
        let pixels = try middlePixels(of: material, renderer)
        return pixels.reduce(.zero, +) / Float(pixels.count)
    }

    private func middlePixels(of material: Material, _ renderer: FrameRenderer) throws -> [SIMD3<Float>] {
        let square = Outline(outer: [[-3, -3], [3, -3], [3, 3], [-3, 3]])
        let slab = try renderer.upload(Extrusion.mesh(of: square, thickness: 0.2))
        let scene = RenderScene(camera: camera, items: [
            DrawItem(mesh: slab, transform: matrix_identity_float4x4, material: material)])
        let image = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height)
        var pixels: [SIMD3<Float>] = []
        for y in 24..<72 {
            for x in 40..<88 {
                let p = image.pixel(x: x, y: y)
                pixels.append(Material.linear(fromSRGB: SIMD3(Float(p.red), Float(p.green), Float(p.blue)) / 255))
            }
        }
        return pixels
    }

    /// Standard deviation.
    private func spread(_ values: [Float]) -> Float {
        let mean = values.reduce(0, +) / Float(values.count)
        return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(values.count)).squareRoot()
    }
}

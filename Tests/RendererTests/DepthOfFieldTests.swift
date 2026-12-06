import Foundation
import Geometry
import Testing
import simd
@testable import Renderer

/// Depth of field (step 7d-2): what is nearer or farther than the focus blurs as a lens's would,
/// while what is in focus stays sharp, and a blurred part in front veils what is behind it.
///
/// The scenes are seen straight down from 20 mm, focused on z = 0, through a lens at f/4: 8 mm
/// fill the image's 384 rows, so 1 mm is 48 pixels. Each slab is 0.1 mm thick, matte gray, its
/// top at a chosen height and one straight edge along the image's columns, so a row across it
/// shows the edge's profile. A lens blurs a point at depth d into a disc whose radius, at the
/// focus plane, is half the aperture × |d − 20| / d; an edge blurred by a disc of radius r rises
/// from 10% to 90% over 1.37 r (the area of a disc's segment).
@Suite struct DepthOfFieldTests {
    static let size = (width: 512, height: 384)
    static let focus: Float = 20
    static let fNumber: Float = 4
    let camera = Camera(position: [0, 0, focus], target: [0, 0, 0], fieldOfView: 2 * atan(0.2),
                        near: 1, far: 100, fNumber: fNumber)
    static let gray = Material.dielectric([0.3, 0.3, 0.3], roughness: 1)
    static let dark = Material.dielectric([0.04, 0.04, 0.04], roughness: 1)

    /// The blur's radius in pixels a thin lens gives a point at `depth`, worked out here from the
    /// lens itself rather than the renderer's code: a full-frame camera (24 mm high sensor) seeing
    /// the 8 mm field at 20 mm is at magnification 3, so its focal length is 20 × 3 / 4 = 15 mm and
    /// its aperture at f/4 is 3.75 mm.
    static func expectedRadius(depth: Float) -> Float {
        let aperture: Float = 15 / fNumber
        return aperture / 2 * abs(depth - focus) / depth * 48
    }

    /// A slab behind the focus blurs its edge over the width the lens predicts, in each way a frame
    /// is drawn: a studio-lit still, a ray-traced still, and window frames studio-lit and
    /// ray-traced with accumulation. 0.5 mm and 1 mm behind: radii of 2.2 and 4.3 pixels.
    @Test(arguments: [Lighting.studio, .rayTraced(samplesPerPixel: 16), .live(.accumulation)])
    func edgesBlurAsTheLensPredicts(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        for height: Float in [-0.5, -1] {
            let scene = RenderScene(camera: camera, items: [try slab(renderer, top: height, edge: 0, material: Self.gray)])
            let image = try render(renderer, scene, lighting)
            let expected = 1.37 * Self.expectedRadius(depth: Self.focus - height)
            let width = try edgeWidth(image, row: Self.size.height / 2)
            #expect(abs(width - expected) < 0.3 * expected + 0.5,
                    "\(lighting) at z \(height): edge rises over \(width) pixels, a lens's over \(expected)")
        }
    }

    /// A slab in focus stays as sharp as without depth of field, though the lens is wide open.
    @Test(arguments: [Lighting.studio, .live(.accumulation)])
    func whatIsInFocusStaysSharp(_ lighting: Lighting) throws {
        let renderer = try FrameRenderer()
        var scene = RenderScene(camera: camera, items: [try slab(renderer, top: 0, edge: 0, material: Self.gray)])
        let blurred = try render(renderer, scene, lighting)
        scene.camera.fNumber = nil
        let sharp = try render(renderer, scene, lighting)
        let largest = zip(blurred.bgraBytes, sharp.bgraBytes).map { abs(Int($0) - Int($1)) }.max() ?? 0
        #expect(largest <= 2, "largest difference from the picture without depth of field: \(largest)")
    }

    /// A slab in focus in front of a blurred one keeps its outline: the blurred slab behind can't
    /// spread over it. The in-focus slab is dark and ends at x = 0; the gray one lies 1 mm below,
    /// across the whole image, blurred by 4.3 pixels.
    @Test func aSharpPartKeepsItsOutlineAgainstABlurredBackground() throws {
        let renderer = try FrameRenderer()
        var scene = RenderScene(camera: camera, items: [
            try slab(renderer, top: 0, edge: 0, material: Self.dark),
            try slab(renderer, top: -1, edge: 10, material: Self.gray),
        ])
        let blurred = try render(renderer, scene, .studio)
        scene.camera.fNumber = nil
        let sharp = try render(renderer, scene, .studio)
        let row = Self.size.height / 2
        // The dark slab's side of the edge (x < 256), up to 1 pixel from it, as without depth of field.
        let edge = Self.size.width / 2
        for x in (edge - 12)..<(edge - 1) {
            let difference = abs(Int(blurred.pixel(x: x, y: row).red) - Int(sharp.pixel(x: x, y: row).red))
            #expect(difference <= 2, "pixel \(x): \(difference) levels from the sharp picture")
        }
    }

    /// A blurred slab in front veils the slab in focus behind it, as a lens does: its edge spreads
    /// both ways from where it would be sharp, its share falling as a disc's segment does. The near
    /// slab is dark, 1 mm above the focus (a radius of 4.5 pixels), ending at x = 0; the gray one
    /// in focus lies across the whole image.
    @Test func aBlurredPartInFrontVeilsWhatIsBehindIt() throws {
        let renderer = try FrameRenderer()
        let scene = RenderScene(camera: camera, items: [
            try slab(renderer, top: 1, edge: 0, material: Self.dark),
            try slab(renderer, top: 0, edge: 10, material: Self.gray),
        ])
        let image = try render(renderer, scene, .studio)
        let radius = Double(Self.expectedRadius(depth: Self.focus - 1))
        // The dark slab's share: 1 on it, 0 on the gray slab. Its sharp edge is where the share
        // crosses a half.
        let share = try linearProfile(image, row: Self.size.height / 2)
        let edge = try crossing(share, 0.5)
        // At each pixel within the blur, the share a disc's segment gives: by symmetry, the dark
        // slab's share x pixels onto the gray equals the gray's share x pixels onto the dark.
        for x in Int(ceil(edge - radius))...Int(floor(edge + radius)) {
            let t = min(max((Double(x) - edge) / radius, -1), 1)
            let expected = (acos(t) - t * (1 - t * t).squareRoot()) / .pi
            #expect(abs(share[x] - expected) < 0.15,
                    "pixel \(x), \(Double(x) - edge) from the edge: dark share \(share[x]), a lens's \(expected)")
        }
    }

    // MARK: - Scenes and measurements

    /// A slab 20 mm square, 0.1 mm thick, its top at `top`, reaching from x = -20 to `edge`
    /// (mm): its edge along the image's columns.
    private func slab(_ renderer: FrameRenderer, top: Float, edge: Float, material: Material) throws -> DrawItem {
        let outline = Outline(outer: [[-20, -10], [Double(edge), -10], [Double(edge), 10], [-20, 10]])
        var place = matrix_identity_float4x4
        place.columns.3 = SIMD4(0, 0, top - 0.1, 1)
        return DrawItem(mesh: try renderer.upload(Extrusion.mesh(of: outline, thickness: 0.1)), transform: place,
                        material: material)
    }

    /// A still, or the last of 16 window frames for a window lighting.
    private func render(_ renderer: FrameRenderer, _ scene: RenderScene, _ lighting: Lighting) throws -> OffscreenImage {
        guard case .live = lighting else {
            return try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                lighting: lighting)
        }
        let history = FrameHistory()
        var last: OffscreenImage?
        for _ in 0..<16 {
            last = try renderer.renderOffscreen(scene, width: Self.size.width, height: Self.size.height,
                                                lighting: lighting, history: history)
        }
        return last!
    }

    /// A row's red channel in linear light, 1 on the slab (as far left as the row goes) and 0
    /// on what lies to the right of it (as far right).
    private func linearProfile(_ image: OffscreenImage, row: Int) throws -> [Double] {
        let values = (0..<image.width).map { FrameRenderer.linear(fromSRGB: image.pixel(x: $0, y: row).red) }
        let (left, right) = (values[8], values[image.width - 9])
        try #require(abs(left - right) > 0.01, "the row shows no edge")
        return values.map { ($0 - right) / (left - right) }
    }

    /// Where the row's profile first falls through `level`, between pixels by a straight line.
    private func crossing(_ profile: [Double], _ level: Double) throws -> Double {
        let i = try #require(profile.indices.dropLast().first { profile[$0] >= level && profile[$0 + 1] < level })
        return Double(i) + (profile[i] - level) / (profile[i] - profile[i + 1])
    }

    /// How many pixels the row's profile takes to fall from 90% to 10%.
    private func edgeWidth(_ image: OffscreenImage, row: Int) throws -> Float {
        let profile = try linearProfile(image, row: row)
        return Float(try crossing(profile, 0.1) - crossing(profile, 0.9))
    }
}

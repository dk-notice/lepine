import Geometry
import Movement
import Renderer
import simd

/// What the window and `--render` both show: the parts, meshed and uploaded once, placed for a
/// given watch time. It connects Movement (where each part is), Geometry (its shape) and the
/// Renderer; the watch logic itself stays in Movement.
///
/// Step 6b shows the going train, the motion works, the hands, the dial, the pallet fork, the
/// balance and its hairspring, and the frame (main plate and bridges, with their jewels, shock
/// settings and screws), in plain colors. The
/// camera, the dial style and whether the frame is shown come from outside: each window has its
/// own camera (`OrbitCamera`); the dial and the frame are settings.
final class MovementScene {
    private let parts: [(part: TrainPart, mesh: MeshHandle)]
    private let dialPlates: [Dial.Style: MeshHandle]
    private let dialPrinting: MeshHandle
    private let frameParts: [MeshHandle]
    /// One per `Hairspring.shapeAngles`; each frame draws the one nearest the balance's angle.
    private let hairsprings: [MeshHandle]

    /// Flat stand-ins for enamel and its printing until step 7a: white and near black, linear RGB.
    static let dialColor: SIMD3<Float> = [0.80, 0.80, 0.78]
    static let printingColor: SIMD3<Float> = [0.02, 0.02, 0.025]
    /// The plates and bridges, until step 7a: darker grays than the wheels' brass, so the wheels
    /// stand out, and the main plate darker than the bridges, so the bridges' edges show without
    /// shadows (step 7b).
    static let plateColor: SIMD3<Float> = [0.22, 0.22, 0.23]
    static let bridgeColor: SIMD3<Float> = [0.36, 0.36, 0.37]

    /// Plain gray metal, linear RGB: brass parts a little darker than steel ones, so wheels and
    /// pinions can be told apart, and the hands a mid steel-blue that reads against both the gray
    /// parts and the dark background, and the pallet stones a deep red. Real materials come in
    /// step 7a.
    static func color(of metal: TrainPart.Metal) -> SIMD3<Float> {
        switch metal {
        case .brass: [0.50, 0.50, 0.51]
        case .steel: [0.68, 0.68, 0.70]
        case .bluedSteel: [0.18, 0.38, 0.95]
        case .ruby: [0.55, 0.03, 0.06]
        }
    }

    /// The main plate and the bridges in their grays; jewels, settings and screws by their metal.
    static func color(of part: FramePart) -> SIMD3<Float> {
        guard part.metal == .brass else { return color(of: part.metal) }
        return part.name == MainPlate.part.name ? plateColor : bridgeColor
    }

    init(renderer: FrameRenderer) throws {
        parts = try Watch.parts.map { ($0, try renderer.upload(TrainPartShape.mesh(for: $0))) }
        var plates: [Dial.Style: MeshHandle] = [:]
        for style in Dial.Style.allCases {
            if let mesh = DialShape.plateMesh(for: style) { plates[style] = try renderer.upload(mesh) }
        }
        dialPlates = plates
        dialPrinting = try renderer.upload(DialShape.printingMesh())
        frameParts = try Frame.parts.map { try renderer.upload(FramePartShape.mesh(for: $0)) }
        hairsprings = try Hairspring.shapeAngles.map { try renderer.upload(HairspringShape.mesh(balanceAngle: $0)) }
    }

    func scene(at time: WatchTime, camera: Camera, dial: Dial.Style, showsFrame: Bool) -> RenderScene {
        let pose = Watch.pose(at: time)
        var items = parts.map { part, mesh in
            let axis = Watch.axis(of: part.arbor)
            let angle = Float(pose.angle(of: part.arbor) + part.mountingAngle)
            let center = SIMD3(Float(axis.x), Float(axis.y), Float((part.bottom + part.top) / 2))
            var transform = simd_float4x4(simd_quatf(angle: angle, axis: [0, 0, 1]))
            transform.columns.3 = SIMD4(center, 1)
            return DrawItem(mesh: mesh, transform: transform, baseColor: Self.color(of: part.metal))
        }
        var spring = Self.fixed(atHeight: (Hairspring.bottom + Hairspring.top) / 2)
        spring.columns.3.x = Float(Balance.axis.x)
        spring.columns.3.y = Float(Balance.axis.y)
        items.append(DrawItem(mesh: hairsprings[Hairspring.shapeIndex(for: pose.balanceAngle)], transform: spring,
                              baseColor: Self.color(of: .bluedSteel)))
        if let plate = dialPlates[dial] {
            items.append(DrawItem(mesh: plate, transform: Self.fixed(atHeight: (Dial.back + Dial.front) / 2),
                                  baseColor: Self.dialColor))
            items.append(DrawItem(mesh: dialPrinting,
                                  transform: Self.fixed(atHeight: (Dial.front + Dial.printingFront) / 2),
                                  baseColor: Self.printingColor))
        }
        if showsFrame {
            items += zip(Frame.parts, frameParts).map { part, mesh in
                DrawItem(mesh: mesh, transform: matrix_identity_float4x4, baseColor: Self.color(of: part))
            }
        }
        return RenderScene(camera: camera, items: items)
    }

    /// A part fixed to the plate, unturned, its mid-height at `z`.
    private static func fixed(atHeight z: Double) -> simd_float4x4 {
        var transform = matrix_identity_float4x4
        transform.columns.3 = SIMD4(0, 0, Float(z), 1)
        return transform
    }
}

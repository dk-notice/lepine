import Geometry
import Movement
import Renderer
import simd

/// What the window and `--render` both show: one calibre's parts, meshed and uploaded once,
/// placed for a given watch time. It connects Movement (where each part is), Geometry (its
/// shape) and the Renderer; the watch logic itself stays in Movement.
///
/// It shows the going train, the motion works, the hands, the dial, the pallet fork, the
/// balance and its hairspring, and the frame (main plate and bridges, with their jewels, shock
/// settings and screws), in plain colors, each placed through the calibre's tree of frames
/// (`Placement`). The camera, the dial style and whether the frame is shown come from outside:
/// each window has its own camera (`OrbitCamera`); the dial and the frame are settings.
final class MovementScene {
    let calibre: Calibre
    private let parts: [(part: TrainPart, mesh: MeshHandle)]
    private let dialPlates: [Dial.Style: MeshHandle]
    private let dialPrinting: MeshHandle
    private let frameParts: [MeshHandle]
    /// One per `HairspringLayout.shapeAngles`; each frame draws the one nearest the balance's angle.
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
    /// The main plate (the first frame part) and the bridges in their grays; jewels, settings
    /// and screws by their metal.
    func color(of part: FramePart) -> SIMD3<Float> {
        guard part.metal == .brass else { return Self.color(of: part.metal) }
        return part.name == calibre.frameParts.first?.name ? Self.plateColor : Self.bridgeColor
    }

    init(renderer: FrameRenderer, calibre: Calibre = .eta6497) throws {
        self.calibre = calibre
        parts = try calibre.parts.map { ($0, try renderer.upload(TrainPartShape.mesh(for: $0))) }
        var plates: [Dial.Style: MeshHandle] = [:]
        for style in Dial.Style.allCases {
            if let mesh = DialShape.plateMesh(for: style, subdialCenter: calibre.subdialCenter) {
                plates[style] = try renderer.upload(mesh)
            }
        }
        dialPlates = plates
        dialPrinting = try renderer.upload(DialShape.printingMesh(subdialCenter: calibre.subdialCenter))
        frameParts = try calibre.frameParts.map { try renderer.upload(FramePartShape.mesh(for: $0)) }
        hairsprings = try calibre.hairspring.shapeAngles.map {
            try renderer.upload(HairspringShape.mesh(calibre.hairspring, balanceAngle: $0))
        }
    }

    func scene(at time: WatchTime, camera: Camera, dial: Dial.Style, showsFrame: Bool) -> RenderScene {
        let pose = calibre.pose(at: time)
        var items = parts.map { part, mesh in
            DrawItem(mesh: mesh,
                     transform: placed(calibre.placement(of: part.arbor), turnedFurther: part.mountingAngle,
                                       atHeight: (part.bottom + part.top) / 2, pose),
                     baseColor: Self.color(of: part.metal))
        }
        let spring = calibre.hairspring
        items.append(DrawItem(mesh: hairsprings[spring.shapeIndex(for: pose.balanceAngle)],
                              transform: placed(calibre.hairspringFrame, atHeight: (spring.bottom + spring.top) / 2,
                                                pose),
                              baseColor: Self.color(of: .bluedSteel)))
        if let plate = dialPlates[dial] {
            items.append(DrawItem(mesh: plate, transform: placed(calibre.dialFrame, atHeight: (Dial.back + Dial.front) / 2, pose),
                                  baseColor: Self.dialColor))
            items.append(DrawItem(mesh: dialPrinting,
                                  transform: placed(calibre.dialFrame, atHeight: (Dial.front + Dial.printingFront) / 2, pose),
                                  baseColor: Self.printingColor))
        }
        if showsFrame {
            // Built in the root's (the main plate's) frame, heights included.
            let root = placed(calibre.placements[0].name, atHeight: 0, pose)
            items += zip(calibre.frameParts, frameParts).map { part, mesh in
                DrawItem(mesh: mesh, transform: root, baseColor: color(of: part))
            }
        }
        return RenderScene(camera: camera, items: items)
    }

    /// A mesh given in the frame named `frame`, its mid-height at `z` along the frame's axis.
    private func placed(_ frame: String, atHeight z: Double, _ pose: Calibre.Pose) -> simd_float4x4 {
        placed(calibre.placement(named: frame), turnedFurther: 0, atHeight: z, pose)
    }

    /// As `Calibre.transform(of:in:)`, but with the frame's own turn done in single precision,
    /// the way parts were placed before the frame tree, so the pictures stay identical to the
    /// last pixel: the angle summed in double, then a single-precision rotation. Only the parent
    /// frames come from Movement in double.
    private func placed(_ p: Placement, turnedFurther extra: Double, atHeight z: Double,
                        _ pose: Calibre.Pose) -> simd_float4x4 {
        var angle = extra
        if case .with(let arbor) = p.turning { angle = pose.angle(of: arbor) + extra }
        var local = simd_float4x4(simd_quatf(vector: SIMD4<Float>(p.orientation.vector)) * simd_quatf(angle: Float(angle), axis: [0, 0, 1]))
        let center = p.origin + p.orientation.act([0, 0, z])
        local.columns.3 = SIMD4(Float(center.x), Float(center.y), Float(center.z), 1)
        guard let parent = p.parent else { return local }
        return Self.float(calibre.transform(of: parent, in: pose)) * local
    }

    /// Movement places parts in double precision; the GPU takes single.
    private static func float(_ m: simd_double4x4) -> simd_float4x4 {
        simd_float4x4(SIMD4<Float>(m.columns.0), SIMD4<Float>(m.columns.1), SIMD4<Float>(m.columns.2),
                      SIMD4<Float>(m.columns.3))
    }
}

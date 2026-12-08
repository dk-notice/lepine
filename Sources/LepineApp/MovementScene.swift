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
/// settings, winding works, regulator and screws), each in its material, placed through the calibre's tree of frames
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

    /// White enamel, glossy, and its printing, near-black and less glossy: non-metals, colors
    /// linear RGB (step 7a).
    static let enamel = Material.dielectric([0.80, 0.80, 0.78], roughness: 0.12)
    static let printing = Material.dielectric([0.02, 0.02, 0.025], roughness: 0.35)
    /// The plates and bridges are rhodium-plated (silver), as on most ETA 6497s, with gilt wheels
    /// (owner, 2026-12-05). The main plate is rougher than the bridges, so their edges show where
    /// they lie on it until shadows come (step 7b).
    static let mainPlate = Material.metal(Material.rhodium, roughness: 0.45)
    static let bridges = Material.metal(Material.rhodium, roughness: 0.28)

    /// Each metal's material (step 7a). Wheels gilt; pinions and arbors polished steel. Blued
    /// steel (screws, hands, hairspring) is steel under a deep-blue oxide film (step 7c-2; the
    /// hands too, owner, 2026-12-06); with bluing off, the step 7a look: the screws plain steel,
    /// the hands and hairspring a plain glossy light blue. Ruby: corundum's reflectance, clear
    /// with ruby's absorption when ray-traced (step 7c-3); studio-lit, a glossy deep-red
    /// non-metal.
    static func material(of metal: TrainPart.Metal, finishes: Finishes) -> Material {
        switch metal {
        case .brass: .metal(Material.gold, roughness: 0.3)
        case .steel: .metal(Material.steel, roughness: 0.15)
        case .bluedSteel: finishes.contains(.bluing) ? .bluedSteel(roughness: 0.15) : unbluedHands
        case .ruby: Material.dielectric([0.55, 0.03, 0.06], roughness: 0.05, reflectance: Material.rubyReflectance)
            .clear(absorption: Material.rubyAbsorption, fluorescence: Material.rubyFluorescence)
        }
    }

    /// The hands' and hairspring's plain light blue of step 7a (owner, 2026-12-04), shown with
    /// bluing off.
    static let unbluedHands = Material.metal([0.18, 0.38, 0.95], roughness: 0.25)

    /// The main plate (the first frame part) and the bridges in rhodium; everything set in or on
    /// them by its metal. With `finishes` on, as a decorated 6497 (step 7c-1): perlage on the
    /// main plate, Côtes de Genève on the bridges and cock, circular graining on the winding
    /// works' wheels.
    static func material(of part: FramePart, in calibre: Calibre, finishes: Finishes) -> Material {
        guard part.metal == .brass else {
            // Unblued, the screws are the plain steel they were before step 7c-2.
            let metal = part.metal == .bluedSteel && !finishes.contains(.bluing) ? .steel : part.metal
            let plain = material(of: metal, finishes: finishes)
            guard let center = part.wheelCenter, finishes.contains(.circularGraining) else { return plain }
            return plain.finished(.circularGraining(center: SIMD2<Float>(center)), anisotropy: grainingAnisotropy)
        }
        if part.name == calibre.frameParts.first?.name {
            return finishes.contains(.perlage) ? mainPlate.finished(.perlage, anisotropy: perlageAnisotropy) : mainPlate
        }
        return finishes.contains(.cotesDeGeneve) ? bridges.finished(.cotesDeGeneve, anisotropy: cotesAnisotropy) : bridges
    }

    /// A moving part's material: by its metal, and with `finishes` on, circular graining round
    /// the arbor on the gilt wheels (toothed brass parts).
    static func material(of part: TrainPart, finishes: Finishes) -> Material {
        let plain = material(of: part.metal, finishes: finishes)
        guard part.metal == .brass, case .toothed = part.shape, finishes.contains(.circularGraining) else { return plain }
        return plain.finished(.circularGraining(center: .zero), anisotropy: grainingAnisotropy)
    }

    /// How strongly each finish stretches reflections across its grooves, chosen by eye from
    /// renders (step 7c-1).
    static let cotesAnisotropy: Float = 0.7
    static let perlageAnisotropy: Float = 0.6
    static let grainingAnisotropy: Float = 0.6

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

    /// `lightTurn`: the studio's turn about the movement's axis (`RenderScene.lightTurn`, step 15).
    func scene(at time: WatchTime, camera: Camera, dial: Dial.Style, showsFrame: Bool,
               finishes: Finishes, lightTurn: Float = 0) -> RenderScene {
        let pose = calibre.pose(at: time)
        // Identities (`DrawItem.identity`): the moving parts by their place in the calibre's list,
        // then the hairspring, the dial and its printing, and the frame parts, each keeping its
        // number whether or not the others are shown.
        var items = parts.enumerated().map { index, entry in
            DrawItem(mesh: entry.mesh,
                     transform: placed(calibre.placement(of: entry.part.arbor), turnedFurther: entry.part.mountingAngle,
                                       atHeight: (entry.part.bottom + entry.part.top) / 2, pose),
                     material: Self.material(of: entry.part, finishes: finishes), identity: index)
        }
        let spring = calibre.hairspring
        items.append(DrawItem(mesh: hairsprings[spring.shapeIndex(for: pose.balanceAngle)],
                              transform: placed(calibre.hairspringFrame, atHeight: (spring.bottom + spring.top) / 2,
                                                pose),
                              material: Self.material(of: .bluedSteel, finishes: finishes),
                              identity: hairspringIdentity))
        if let plate = dialPlates[dial] {
            items.append(DrawItem(mesh: plate, transform: placed(calibre.dialFrame, atHeight: (Dial.back + Dial.front) / 2, pose),
                                  material: Self.enamel, identity: hairspringIdentity + 1))
            items.append(DrawItem(mesh: dialPrinting,
                                  transform: placed(calibre.dialFrame, atHeight: (Dial.front + Dial.printingFront) / 2, pose),
                                  material: Self.printing, identity: hairspringIdentity + 2))
        }
        if showsFrame {
            // Built in the root's (the main plate's) frame, heights included.
            let root = placed(calibre.placements[0].name, atHeight: 0, pose)
            items += zip(calibre.frameParts, frameParts).enumerated().map { index, entry in
                DrawItem(mesh: entry.1, transform: root, material: Self.material(of: entry.0, in: calibre, finishes: finishes),
                         identity: hairspringIdentity + 3 + index)
            }
        }
        return RenderScene(camera: camera, items: items, lightTurn: lightTurn)
    }

    /// The hairspring's identity: the one after the moving parts'.
    private var hairspringIdentity: Int { parts.count }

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

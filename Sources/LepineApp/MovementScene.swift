import Geometry
import Movement
import Renderer
import simd

/// What the window and `--render` both show: the parts, meshed and uploaded once, placed for a
/// given watch time. It connects Movement (where each part is), Geometry (its shape) and the
/// Renderer; the watch logic itself stays in Movement.
///
/// Step 4a shows the going train, the motion works and the hands, plain gray, without plates or
/// dial. The camera comes from outside (`OrbitCamera`): each window has its own.
final class MovementScene {
    private let parts: [(part: TrainPart, mesh: MeshHandle)]

    /// Plain gray metal, linear RGB: brass parts a little darker than steel ones, so wheels and
    /// pinions can be told apart, and the hands a mid steel-blue that reads against both the gray
    /// parts and the dark background. Real materials
    /// come in step 7a.
    static func color(of metal: TrainPart.Metal) -> SIMD3<Float> {
        switch metal {
        case .brass: [0.50, 0.50, 0.51]
        case .steel: [0.68, 0.68, 0.70]
        case .bluedSteel: [0.18, 0.38, 0.95]
        }
    }

    init(renderer: FrameRenderer) throws {
        parts = try Watch.parts.map { ($0, try renderer.upload(TrainPartShape.mesh(for: $0))) }
    }

    func scene(at time: WatchTime, camera: Camera) -> RenderScene {
        let items = parts.map { part, mesh in
            let axis = GoingTrain.axis(of: part.arbor)
            let angle = Float(GoingTrain.angle(of: part.arbor, at: time) + part.mountingAngle)
            let center = SIMD3(Float(axis.x), Float(axis.y), Float((part.bottom + part.top) / 2))
            var transform = simd_float4x4(simd_quatf(angle: angle, axis: [0, 0, 1]))
            transform.columns.3 = SIMD4(center, 1)
            return DrawItem(mesh: mesh, transform: transform, baseColor: Self.color(of: part.metal))
        }
        return RenderScene(camera: camera, items: items)
    }
}

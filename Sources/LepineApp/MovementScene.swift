import Geometry
import Movement
import Renderer
import simd

/// What the window and `--render` both show: the parts, meshed and uploaded once, placed for a
/// given watch time. It connects Movement (where each part is), Geometry (its shape) and the
/// Renderer; the watch logic itself stays in Movement.
///
/// Step 3 shows the going train, plain gray, without plates.
final class MovementScene {
    private let parts: [(part: TrainPart, mesh: MeshHandle)]

    /// Seen from the back (+Z, where the train is), tilted 35° so the wheels' thickness shows,
    /// aimed near the middle of the train. The distance fits the train (about 25 × 28 mm, barrel
    /// to escape wheel) in a 30° field of view with a margin.
    static let camera: Camera = {
        let tilt: Float = 35 * .pi / 180, distance: Float = 50
        let target: SIMD3<Float> = [-2.5, -2.5, 0]
        return Camera(position: target + [0, -distance * sin(tilt), distance * cos(tilt)], target: target,
                      fieldOfView: 30 * .pi / 180, near: 5, far: 200)
    }()

    /// Plain gray metal, linear RGB: brass parts a little darker than steel ones, so wheels and
    /// pinions can be told apart. Real materials come in step 7a.
    static let brassGray: SIMD3<Float> = [0.50, 0.50, 0.51]
    static let steelGray: SIMD3<Float> = [0.68, 0.68, 0.70]

    init(renderer: FrameRenderer) throws {
        parts = try GoingTrain.parts.map { ($0, try renderer.upload(TrainPartShape.mesh(for: $0))) }
    }

    func scene(at time: WatchTime) -> RenderScene {
        let items = parts.map { part, mesh in
            let axis = GoingTrain.axis(of: part.arbor)
            let angle = Float(GoingTrain.angle(of: part.arbor, at: time))
            let center = SIMD3(Float(axis.x), Float(axis.y), Float((part.bottom + part.top) / 2))
            var transform = simd_float4x4(simd_quatf(angle: angle, axis: [0, 0, 1]))
            transform.columns.3 = SIMD4(center, 1)
            let color = part.metal == .brass ? Self.brassGray : Self.steelGray
            return DrawItem(mesh: mesh, transform: transform, baseColor: color)
        }
        return RenderScene(camera: Self.camera, items: items)
    }
}

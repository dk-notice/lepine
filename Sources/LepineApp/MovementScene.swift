import Geometry
import Movement
import Renderer
import simd

/// What the window and `--render` both show: the parts, meshed and uploaded once, placed for a
/// given watch time. It connects Movement (where each part is), Geometry (its shape) and the
/// Renderer; the watch logic itself stays in Movement.
///
/// Step 2 shows a single sample wheel; step 3 replaces it with the going train.
final class MovementScene {
    private let wheel: MeshHandle

    /// Seen from the back (+Z, where the train is), tilted 35° so the wheel's thickness shows.
    /// The distance fits the wheel (about 4.4 mm radius) in a 30° field of view with a margin.
    static let camera: Camera = {
        let tilt: Float = 35 * .pi / 180, distance: Float = 22
        return Camera(position: [0, -distance * sin(tilt), distance * cos(tilt)], target: [0, 0, 0],
                      fieldOfView: 30 * .pi / 180, near: 1, far: 100)
    }()

    /// Plain gray metal, linear RGB. Real materials come in step 7a.
    static let metalGray: SIMD3<Float> = [0.55, 0.55, 0.56]

    init(renderer: FrameRenderer) throws {
        wheel = try renderer.upload(WheelShape.mesh(for: SampleWheel.spec))
    }

    func scene(at time: WatchTime) -> RenderScene {
        let angle = Float(SampleWheel.angle(at: time))
        let transform = simd_float4x4(simd_quatf(angle: angle, axis: [0, 0, 1]))
        return RenderScene(camera: Self.camera,
                           items: [DrawItem(mesh: wheel, transform: transform, baseColor: Self.metalGray)])
    }
}

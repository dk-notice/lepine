import simd

/// Where the scene is seen from: a perspective camera looking at a target. Millimeters and
/// radians, in the movement's frame (CLAUDE.md, "Units").
public struct Camera: Sendable {
    public var position: SIMD3<Float>
    public var target: SIMD3<Float>
    public var up: SIMD3<Float>
    /// Vertical field of view.
    public var fieldOfView: Float
    public var near: Float
    public var far: Float
    /// The lens's f-number, for depth of field focused on `target` (step 7d-2, `DepthOfField`):
    /// smaller is a wider aperture and less in focus. Nil: everything sharp, as a pinhole sees it.
    public var fNumber: Float?

    public init(position: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float> = [0, 1, 0],
                fieldOfView: Float, near: Float, far: Float, fNumber: Float? = nil) {
        self.position = position
        self.target = target
        self.up = up
        self.fieldOfView = fieldOfView
        self.near = near
        self.far = far
        self.fNumber = fNumber
    }

    /// World to view space: right-handed, the camera looking down its own -Z.
    var viewMatrix: simd_float4x4 {
        let f = simd_normalize(target - position)
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)
        return simd_float4x4(columns: (
            SIMD4(s.x, u.x, -f.x, 0),
            SIMD4(s.y, u.y, -f.y, 0),
            SIMD4(s.z, u.z, -f.z, 0),
            SIMD4(-simd_dot(s, position), -simd_dot(u, position), simd_dot(f, position), 1)))
    }

    /// View to clip space, with Metal's depth range of 0 (near) to 1 (far).
    func projectionMatrix(aspectRatio: Float) -> simd_float4x4 {
        let ys = 1 / tan(fieldOfView / 2)
        let xs = ys / aspectRatio
        let zs = far / (near - far)
        return simd_float4x4(columns: (
            SIMD4(xs, 0, 0, 0),
            SIMD4(0, ys, 0, 0),
            SIMD4(0, 0, zs, -1),
            SIMD4(0, 0, zs * near, 0)))
    }
}

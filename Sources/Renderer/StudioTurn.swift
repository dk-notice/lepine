import simd

/// How the studio stands round the movement: turned `FrameRenderer.environmentTurn` about +Y (its
/// set place, chosen by eye in step 7a), then `light` about +Z, the movement's axis (the moving
/// light, step 15). Swift's copy of `fromStudio` in MeshShading.h, for the shadow maps' lights.
struct StudioTurn {
    var light: Float

    /// A direction in the studio's own frame, in the world.
    func toWorld(_ d: SIMD3<Float>) -> SIMD3<Float> {
        let c = cos(FrameRenderer.environmentTurn), s = sin(FrameRenderer.environmentTurn)
        let y = SIMD3(c * d.x + s * d.z, d.y, -s * d.x + c * d.z)
        let cz = cos(light), sz = sin(light)
        return SIMD3(cz * y.x - sz * y.y, sz * y.x + cz * y.y, y.z)
    }
}

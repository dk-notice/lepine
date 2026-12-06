import Testing
@testable import LepineApp
@testable import Renderer
import simd

/// The window's camera: panning (step 9) moves the point it looks at and turns round, following
/// the pointer, within a limit; orbiting and the presets keep working round that point.
@Suite struct OrbitCameraTests {
    /// Where a point lands in a view `size` points across, from its bottom left corner (up is +y).
    private func screenPoint(of point: SIMD3<Double>, seenBy camera: OrbitCamera,
                             size: SIMD2<Double>) -> SIMD2<Double> {
        let lens = camera.camera()
        let clip = lens.projectionMatrix(aspectRatio: Float(size.x / size.y)) * lens.viewMatrix
            * SIMD4<Float>(SIMD3<Float>(point), 1)
        let ndc = SIMD2<Double>(Double(clip.x / clip.w), Double(clip.y / clip.w))
        return (ndc + 1) / 2 * size
    }

    /// The point under the pointer when the pan starts is still under it when the pan ends, near
    /// or far, from the back or tilted: the picture moves exactly as far as the pointer.
    @Test(arguments: [OrbitCamera.back, .dial, OrbitCamera(yaw: 0.7, pitch: -0.4, distance: 30),
                      OrbitCamera(yaw: 2, pitch: 1.2, distance: 200)])
    func panningFollowsThePointer(start: OrbitCamera) {
        let size = SIMD2<Double>(1280, 800)
        var camera = start
        let grabbed = camera.target  // at the focus plane, where the pan is exact
        let before = screenPoint(of: grabbed, seenBy: camera, size: size)
        camera.pan(right: 120, up: -45, viewHeight: size.y)
        let after = screenPoint(of: grabbed, seenBy: camera, size: size)
        #expect(simd_distance(after - before, [120, -45]) < 0.01)
    }

    /// However far it is dragged, the target stops `panLimit` from the movement's center, so the
    /// movement can't be lost off the screen.
    @Test func panningStopsAtTheLimit() {
        var camera = OrbitCamera.back
        camera.zoom(by: 0.1)  // far out, where each point moves the most
        for _ in 0..<50 { camera.pan(right: 500, up: 300, viewHeight: 800) }
        #expect(abs(simd_distance(camera.target, OrbitCamera.center) - OrbitCamera.panLimit) < 1e-9)
        // Panning back in still works from the limit.
        camera.pan(right: -100, up: 0, viewHeight: 800)
        #expect(simd_distance(camera.target, OrbitCamera.center) < OrbitCamera.panLimit)
    }

    /// After a pan, orbiting and zooming turn round the panned point: the camera keeps looking at
    /// it, at the chosen distance.
    @Test func orbitingTurnsRoundThePannedPoint() {
        var camera = OrbitCamera.back
        camera.pan(right: 200, up: 100, viewHeight: 800)
        let panned = camera.target
        camera.drag(dx: 80, dy: -30)
        camera.zoom(by: 1.5)
        let lens = camera.camera()
        #expect(simd_distance(SIMD3<Double>(lens.target), panned) < 1e-5)
        #expect(abs(Double(simd_distance(lens.position, lens.target)) - camera.distance) < 1e-4)
    }

    /// The presets and Reset View (which sets `.back`) look at the movement's center; a view with
    /// no height (a window not yet laid out) doesn't pan.
    @Test func presetsLookAtTheCenter() {
        for preset in [OrbitCamera.back, .backFlat, .dial] {
            #expect(preset.target == OrbitCamera.center)
            #expect(SIMD3<Double>(preset.camera().target) == OrbitCamera.center)
        }
        var camera = OrbitCamera.back
        camera.pan(right: 10, up: 10, viewHeight: 0)
        #expect(camera == .back)
    }
}

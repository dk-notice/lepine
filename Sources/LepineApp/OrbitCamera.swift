import Foundation
import Renderer
import simd

/// The viewer's position round the movement: turned about the vertical (yaw) and tilted
/// (pitch), at a distance from the movement's center. Dragging changes the angles, scrolling or
/// pinching the distance; `--render --view` picks a preset.
///
/// Angles in radians. At yaw 0 and pitch 0 the camera looks straight at the back (from +Z), with
/// 12 o'clock (+Y) up; yaw π looks at the dial. Positive pitch moves the camera down, so it looks
/// up at the parts and their thickness shows.
struct OrbitCamera: Equatable {
    var yaw: Double
    var pitch: Double
    var distance: Double

    /// Tilted 35°, as the back has been seen since step 2, so the wheels' thickness shows.
    static let back = OrbitCamera(yaw: 0, pitch: 35 * .pi / 180, distance: defaultDistance)
    /// Straight at the back, untilted: for checking how flat parts sit against each other (the
    /// escapement's stones and teeth) without perspective hiding the gaps.
    static let backFlat = OrbitCamera(yaw: 0, pitch: 0, distance: defaultDistance)
    /// Straight at the dial, as a watch is photographed, so the time reads plainly.
    static let dial = OrbitCamera(yaw: .pi, pitch: 0, distance: defaultDistance)

    /// Fits the movement's Ø 36.6 mm (ETA) in the 30° field of view with a margin.
    static let defaultDistance = 80.0
    /// Close enough for a look at single parts, far enough that the nearest one stays in front of
    /// the near plane; far enough out to see the movement small.
    static let distanceRange = 25.0...250.0
    /// Pitch stops at straight above and straight below, so dragging up and down never flips the
    /// picture over.
    static let pitchRange = -Double.pi / 2...Double.pi / 2

    /// The middle of the movement's height (the main plate's dial side is near z −2.25, the
    /// bridges' tops near +2): the point the camera turns round.
    static let target: SIMD3<Float> = [0, 0, -1]

    /// A drag: yaw follows horizontal movement, pitch vertical. `radiansPerPoint` sets how far.
    mutating func drag(dx: Double, dy: Double) {
        let radiansPerPoint = 0.01
        yaw += dx * radiansPerPoint
        pitch = min(max(pitch + dy * radiansPerPoint, Self.pitchRange.lowerBound), Self.pitchRange.upperBound)
    }

    /// Zooms by a factor: above 1 moves closer.
    mutating func zoom(by factor: Double) {
        distance = min(max(distance / factor, Self.distanceRange.lowerBound), Self.distanceRange.upperBound)
    }

    /// The renderer's camera, its lens at `aperture`. The offset from the target is +Z turned by
    /// pitch about X, then yaw about Y; "up" is +Y turned the same way, so it is never parallel to
    /// the view direction.
    func camera(aperture: Aperture = .off) -> Camera {
        let turn = simd_quatd(angle: yaw, axis: [0, 1, 0]) * simd_quatd(angle: pitch, axis: [1, 0, 0])
        let offset = SIMD3<Float>(turn.act([0, 0, distance]))
        let up = SIMD3<Float>(turn.act([0, 1, 0]))
        return Camera(position: Self.target + offset, target: Self.target, up: up,
                      fieldOfView: 30 * .pi / 180, near: 1, far: 500, fNumber: aperture.fNumber)
    }
}

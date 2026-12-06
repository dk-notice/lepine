import Foundation
import Renderer
import simd

/// The viewer's position round the movement: turned about the vertical (yaw) and tilted
/// (pitch), at a distance from a target point, the movement's center until panned. Dragging
/// changes the angles, shift- or right-dragging moves the target (step 9), scrolling or pinching
/// the distance; `--render --view` picks a preset.
///
/// Angles in radians. At yaw 0 and pitch 0 the camera looks straight at the back (from +Z), with
/// 12 o'clock (+Y) up; yaw π looks at the dial. Positive pitch moves the camera down, so it looks
/// up at the parts and their thickness shows.
struct OrbitCamera: Equatable {
    var yaw: Double
    var pitch: Double
    var distance: Double
    /// The point the camera looks at and turns round: `center` until panned.
    var target: SIMD3<Double> = center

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
    /// bridges' tops near +2): the point the camera turns round until panned.
    static let center: SIMD3<Double> = [0, 0, -1]
    /// How far panning may move the target from `center`: the movement is Ø 36.6 mm (ETA), so
    /// from about 45 mm out (the start is 80) part of it stays in view even at the limit.
    static let panLimit = 30.0
    /// Vertical field of view, 30°.
    static let fieldOfView = 30 * Double.pi / 180

    /// A drag: yaw follows horizontal movement, pitch vertical. `radiansPerPoint` sets how far.
    mutating func drag(dx: Double, dy: Double) {
        let radiansPerPoint = 0.01
        yaw += dx * radiansPerPoint
        pitch = min(max(pitch + dy * radiansPerPoint, Self.pitchRange.lowerBound), Self.pitchRange.upperBound)
    }

    /// A pan: the picture moves `right` and `up` points in a view `viewHeight` points tall, the
    /// target moving the other way across the screen. Scaled by the field's height at the
    /// target, so the point under the pointer stays under it at any zoom. The target stops
    /// `panLimit` from the center.
    mutating func pan(right: Double, up: Double, viewHeight: Double) {
        guard viewHeight > 0 else { return }
        let millimetersPerPoint = 2 * distance * tan(Self.fieldOfView / 2) / viewHeight
        let turn = orientation
        let move = turn.act([1, 0, 0]) * right + turn.act([0, 1, 0]) * up
        var offset = target - move * millimetersPerPoint - Self.center
        let length = simd_length(offset)
        if length > Self.panLimit { offset *= Self.panLimit / length }
        target = Self.center + offset
    }

    /// Within the limits dragging, zooming and panning keep to: pitch and distance in their
    /// ranges, the target within `panLimit` of the center. For a camera set directly (the
    /// control channel's `camera` command).
    func clamped() -> OrbitCamera {
        var camera = self
        camera.pitch = min(max(pitch, Self.pitchRange.lowerBound), Self.pitchRange.upperBound)
        camera.distance = min(max(distance, Self.distanceRange.lowerBound), Self.distanceRange.upperBound)
        let offset = target - Self.center
        let length = simd_length(offset)
        if length > Self.panLimit { camera.target = Self.center + offset * (Self.panLimit / length) }
        return camera
    }

    /// Zooms by a factor: above 1 moves closer.
    mutating func zoom(by factor: Double) {
        distance = min(max(distance / factor, Self.distanceRange.lowerBound), Self.distanceRange.upperBound)
    }

    /// The renderer's camera, its lens at `aperture`. The offset from the target is +Z turned by
    /// pitch about X, then yaw about Y; "up" is +Y turned the same way, so it is never parallel to
    /// the view direction.
    func camera(aperture: Aperture = .off) -> Camera {
        let turn = orientation
        let position = SIMD3<Float>(target + turn.act([0, 0, distance]))
        let up = SIMD3<Float>(turn.act([0, 1, 0]))
        return Camera(position: position, target: SIMD3<Float>(target), up: up,
                      fieldOfView: Float(Self.fieldOfView), near: 1, far: 500, fNumber: aperture.fNumber)
    }

    /// Pitch about X, then yaw about Y: turns the camera's own axes (+X right, +Y up, +Z back
    /// towards the viewer) into the movement's.
    private var orientation: simd_quatd {
        simd_quatd(angle: yaw, axis: [0, 1, 0]) * simd_quatd(angle: pitch, axis: [1, 0, 0])
    }
}

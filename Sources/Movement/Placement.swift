import simd

/// One frame of a calibre's tree of frames: where a set of parts sits, given relative to a
/// parent frame. The root is the main plate's frame (millimeters, the plate's center at the
/// origin, +Z towards the back). Each arbor has a frame that turns with it about its own Z axis;
/// the parts on that arbor are given in it (`TrainPart`), the axis along Z.
///
/// A frame placed in another moves with it: a tourbillon's cage would be a frame turning with
/// its arbor, with the escapement's arbors placed in it; a multi-axis tourbillon nests tilted
/// cages. The ETA 6497 needs only the plate, its arbors and two fixed frames
/// (`Calibre.eta6497`).
public struct Placement: Sendable {
    public enum Turning: Sendable, Equatable {
        /// Fixed in its parent.
        case fixed
        /// Turned about its own Z axis by the arbor's angle (`Calibre.Pose.angle(of:)`).
        case with(Arbor)
    }

    public var name: String
    /// nil only for the root.
    public var parent: String?
    /// Where the frame's origin sits in its parent's frame.
    public var origin: SIMD3<Double>
    /// How the frame is tilted in its parent, before it turns: none for every frame of the 6497.
    public var orientation: simd_quatd
    public var turning: Turning

    public init(_ name: String, in parent: String?, at origin: SIMD3<Double> = .zero,
                orientation: simd_quatd = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1), turning: Turning = .fixed) {
        self.name = name
        self.parent = parent
        self.origin = origin
        self.orientation = orientation
        self.turning = turning
    }

    /// The frame of an arbor whose axis crosses its parent's XY plane at `axis`.
    public static func arbor(_ arbor: Arbor, in parent: String, at axis: SIMD2<Double>) -> Placement {
        Placement(arbor.name, in: parent, at: SIMD3(axis.x, axis.y, 0), turning: .with(arbor))
    }

    /// The frame's place in its parent with the frame turned `angle` and then `offset` added
    /// along its own axes: a point p in the frame's own coordinates is at transform × p in the
    /// parent's.
    public func transform(turnedBy angle: Double, offset: SIMD3<Double> = .zero) -> simd_double4x4 {
        let rotation = orientation * simd_quatd(angle: angle, axis: [0, 0, 1])
        var m = simd_double4x4(rotation)
        m.columns.3 = SIMD4(origin + orientation.act(offset), 1)
        return m
    }
}

/// The ETA 6497 as it was reached before calibres existed: every part, the meshings, the axes
/// and a pose at any moment, now `Calibre.eta6497`'s. Kept so the earlier tests read as they
/// were written; new code takes a `Calibre`.
public enum Watch {
    public static var parts: [TrainPart] { Calibre.eta6497.parts }

    /// The going train's meshings, then the motion works', each in order of power flow.
    public static var meshings: [Meshing] { ETA6497.train.meshings }

    /// Where the arbor's axis crosses the plate. Not through `Calibre.eta6497`: the frame's
    /// parts (`Jewels`, `Bridges`) are placed by it while the calibre is being put together.
    public static func axis(of arbor: Arbor) -> SIMD2<Double> { ETA6497.axis(of: arbor) }

    /// The arbor's angle at `time`. For many arbors at one moment, use `pose(at:)`: the
    /// escapement's work is done once there.
    public static func angle(of arbor: Arbor, at time: WatchTime) -> Double {
        pose(at: time).angle(of: arbor)
    }

    public typealias Pose = Calibre.Pose

    public static func pose(at time: WatchTime) -> Pose { Calibre.eta6497.pose(at: time) }
}

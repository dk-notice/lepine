/// The whole movement as modeled so far: every part, every pair of gears in mesh, and where each
/// arbor is and how it is turned at any moment. What the app draws and what the clearance tests
/// check.
public enum Watch {
    public static let parts: [TrainPart] = GoingTrain.parts + MotionWorks.parts + Hand.parts + PalletFork.parts

    /// The going train's meshings, then the motion works', each in order of power flow.
    public static let meshings: [GoingTrain.Meshing] = GoingTrain.meshings + MotionWorks.meshings

    /// Where the arbor's axis crosses the plate.
    public static func axis(of arbor: Arbor) -> SIMD2<Double> {
        arbor == .palletFork ? PalletFork.pivot : GoingTrain.axis(of: arbor)
    }

    /// The arbor's angle at `time`: through the gear train, or the fork's rocking. For many
    /// arbors at one moment, use `pose(at:)`: the escapement's work is done once there.
    public static func angle(of arbor: Arbor, at time: WatchTime) -> Double {
        pose(at: time).angle(of: arbor)
    }

    /// Every arbor's angle at one moment. During a beat, finding where the escape wheel stands
    /// takes a search against the stones (`Escapement`); a pose does it once for all the parts.
    public struct Pose: Sendable {
        /// `Escapement.trainBeats(at:)`
        public var trainBeats: Double
        public var forkAngle: Double

        public func angle(of arbor: Arbor) -> Double {
            arbor == .palletFork ? forkAngle : GoingTrain.angle(of: arbor, beats: trainBeats)
        }
    }

    public static func pose(at time: WatchTime) -> Pose {
        Pose(trainBeats: Escapement.trainBeats(at: time), forkAngle: Escapement.forkAngle(at: time))
    }
}

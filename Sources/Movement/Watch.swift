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

    /// The arbor's angle at `time`: through the gear train, or the fork's rocking.
    public static func angle(of arbor: Arbor, at time: WatchTime) -> Double {
        arbor == .palletFork ? Escapement.forkAngle(at: time) : GoingTrain.angle(of: arbor, at: time)
    }
}

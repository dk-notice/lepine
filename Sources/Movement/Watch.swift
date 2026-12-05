/// The whole movement as modeled so far: every part, and every pair of gears in mesh. What the
/// app draws and what the clearance tests check.
public enum Watch {
    public static let parts: [TrainPart] = GoingTrain.parts + MotionWorks.parts + Hand.parts

    /// The going train's meshings, then the motion works', each in order of power flow.
    public static let meshings: [GoingTrain.Meshing] = GoingTrain.meshings + MotionWorks.meshings
}

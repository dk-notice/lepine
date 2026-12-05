/// The movement's fixed parts: the main plate and the bridges (`MainPlate`, `Bridges`). What the
/// app draws when View → Frame is on, and what the frame's clearance tests check against every
/// moving part.
public enum Frame {
    /// The main plate first, then the bridges.
    public static let parts: [FramePart] = [
        MainPlate.part, Bridges.barrelBridge, Bridges.trainWheelBridge, Bridges.palletBridge, Bridges.balanceCock,
    ]

    /// The frame's lowest and highest faces: the main plate's dial side and the bridges' backs.
    public static var heightRange: (bottom: Double, top: Double) {
        let slabs = parts.flatMap(\.slabs)
        return (slabs.map(\.bottom).min()!, slabs.map(\.top).max()!)
    }
}

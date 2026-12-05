/// The movement's fixed parts: the main plate and the bridges (`MainPlate`, `Bridges`), and what
/// is set in them: the jewels, the balance's shock settings and the screws (`Jewels`,
/// `ShockSettings`, `Screws`). What the app draws when View → Frame is on, and what the frame's
/// clearance tests check against every moving part.
public enum Frame {
    /// The main plate and the bridges, the main plate first.
    public static let platesAndBridges: [FramePart] = [
        MainPlate.part, Bridges.barrelBridge, Bridges.trainWheelBridge, Bridges.palletBridge, Bridges.balanceCock,
    ]

    /// Everything fixed: the plates and bridges, then the jewels, shock settings and screws.
    public static let parts: [FramePart] = platesAndBridges + Jewels.parts + ShockSettings.parts + Screws.parts

    /// The frame's lowest and highest faces: the main plate's dial side and the bridges' backs.
    public static var heightRange: (bottom: Double, top: Double) {
        let slabs = parts.flatMap(\.slabs)
        return (slabs.map(\.bottom).min()!, slabs.map(\.top).max()!)
    }
}

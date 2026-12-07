/// The movement's fixed parts: the main plate and the bridges (`MainPlate`, `Bridges`), and what
/// is set in them or on them: the jewels, the balance's shock settings, the winding works, the
/// regulator and the screws (`Jewels`, `ShockSettings`, `WindingWorks`, `Regulator`, `Screws`). What the app draws when Movement → Frame is on, and what the frame's
/// clearance tests check against every moving part.
public enum Frame {
    /// The main plate and the bridges, the main plate first.
    public static let platesAndBridges: [FramePart] = [
        MainPlate.part, Bridges.barrelBridge, Bridges.trainWheelBridge, Bridges.palletBridge, Bridges.balanceCock,
    ]

    /// What is set in or on the plates and bridges: the jewels, shock settings, winding works,
    /// regulator and screws.
    public static let fittings: [FramePart] = Jewels.parts + ShockSettings.parts + WindingWorks.parts + Regulator.parts
        + Screws.parts

    /// Everything fixed: the plates and bridges, then the fittings.
    public static let parts: [FramePart] = platesAndBridges + fittings

    /// The frame's lowest and highest faces: the main plate's dial side and the bridges' backs.
    public static var heightRange: (bottom: Double, top: Double) {
        let slabs = parts.flatMap(\.slabs)
        return (slabs.map(\.bottom).min()!, slabs.map(\.top).max()!)
    }
}

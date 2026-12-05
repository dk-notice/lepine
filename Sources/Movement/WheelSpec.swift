/// The measurements of one toothed wheel: what the Geometry module needs to build its mesh, and
/// what the gear train needs to place it (from step 3). Lengths in millimeters.
///
/// A watch wheel is a thin brass disc: a toothed rim, joined by spokes ("crossings") to a hub
/// that is riveted onto its arbor. Terms: `docs/how-it-works.md`.
public struct WheelSpec: Sendable, Equatable {
    public var toothCount: Int
    /// Tooth size. The pitch circle, where meshing wheels touch, has diameter module × teeth.
    public var module: Double
    public var thickness: Double
    public var spokeCount: Int
    public var spokeWidth: Double
    /// Radial width of the solid rim between the tooth roots and the openings.
    public var rimWidth: Double
    public var hubDiameter: Double
    public var arborHoleDiameter: Double

    public init(toothCount: Int, module: Double, thickness: Double, spokeCount: Int,
                spokeWidth: Double, rimWidth: Double, hubDiameter: Double,
                arborHoleDiameter: Double) {
        self.toothCount = toothCount
        self.module = module
        self.thickness = thickness
        self.spokeCount = spokeCount
        self.spokeWidth = spokeWidth
        self.rimWidth = rimWidth
        self.hubDiameter = hubDiameter
        self.arborHoleDiameter = arborHoleDiameter
    }

    /// Radius of the pitch circle: module × teeth / 2. Two meshing wheels' centers sit the sum of
    /// their pitch radii apart.
    public var pitchRadius: Double { module * Double(toothCount) / 2 }
}

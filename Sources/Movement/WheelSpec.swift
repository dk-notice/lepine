/// The measurements of one toothed wheel or pinion: what the Geometry module needs to build its
/// mesh, and what the gear train needs to place it. Lengths in millimeters.
///
/// A watch wheel is a thin brass disc: a toothed rim, joined by spokes ("crossings") to a hub
/// that is riveted onto its arbor. A pinion is the small steel gear cut into an arbor; its teeth
/// are called leaves. Terms: `docs/how-it-works.md`.
public struct WheelSpec: Sendable, Equatable {
    /// Wheels and pinions have differently shaped teeth (`WheelShape`): a wheel's are wide with
    /// pointed tips, a pinion's leaves narrow with rounded ones, so a wheel's tooth fits between
    /// two leaves. The escape wheel's club teeth work with the pallet stones instead of meshing
    /// with a gear; their profile is measured, so `module` doesn't shape them.
    public enum Form: Sendable, Equatable {
        case wheel, pinion
        case clubTooth(ClubTooth)
    }

    public var form: Form
    public var toothCount: Int
    /// Tooth size. The pitch circle, where meshing wheels touch, has diameter module × teeth.
    public var module: Double
    public var thickness: Double
    /// 0 for a solid disc (a pinion, or the barrel's toothed end): then the spoke, rim and hub
    /// measurements are not used.
    public var spokeCount: Int
    public var spokeWidth: Double
    /// Radial width of the solid rim between the tooth roots and the openings.
    public var rimWidth: Double
    public var hubDiameter: Double
    /// 0 for none.
    public var arborHoleDiameter: Double

    public init(form: Form = .wheel, toothCount: Int, module: Double, thickness: Double,
                spokeCount: Int, spokeWidth: Double, rimWidth: Double, hubDiameter: Double,
                arborHoleDiameter: Double) {
        self.form = form
        self.toothCount = toothCount
        self.module = module
        self.thickness = thickness
        self.spokeCount = spokeCount
        self.spokeWidth = spokeWidth
        self.rimWidth = rimWidth
        self.hubDiameter = hubDiameter
        self.arborHoleDiameter = arborHoleDiameter
    }

    /// A solid pinion, cut into its arbor (no hole: the arbor drawn through it is the same steel).
    public static func pinion(leaves: Int, module: Double, thickness: Double) -> WheelSpec {
        WheelSpec(form: .pinion, toothCount: leaves, module: module, thickness: thickness,
                  spokeCount: 0, spokeWidth: 0, rimWidth: 0, hubDiameter: 0, arborHoleDiameter: 0)
    }

    /// Radius of the pitch circle: module × teeth / 2. Two meshing wheels' centers sit the sum of
    /// their pitch radii apart.
    public var pitchRadius: Double { module * Double(toothCount) / 2 }
}

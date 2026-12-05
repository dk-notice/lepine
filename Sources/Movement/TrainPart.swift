/// One solid piece fixed to an arbor and turning with it: a wheel, a pinion, the barrel's drum,
/// a pipe, a hand, a piece of the pallet fork, or the arbor itself. Placed by its
/// arbor's axis (`GoingTrain.axis(of:)`), its height along that axis, and the angle it is fixed at
/// on the arbor.
public struct TrainPart: Sendable {
    public enum Shape: Sendable, Equatable {
        case toothed(WheelSpec)
        /// A plain disc or cylinder, with an optional hole (radius 0 for none).
        case round(radius: Double, holeRadius: Double)
        case hand(HandSpec)
        /// Any flat shape: its corners counterclockwise round its boundary, in the part's own
        /// frame (the arbor's axis at the origin). The pallet fork's lever, arms and stones.
        case outline([SIMD2<Double>])
    }

    /// Wheels and the barrel are brass (gilded on the 6497); pinions, arbors and the pallet fork
    /// are steel; the hands are blued steel; the pallet stones are synthetic ruby.
    public enum Metal: Sendable {
        case brass, steel, bluedSteel, ruby
    }

    public var name: String
    public var arbor: Arbor
    public var shape: Shape
    public var metal: Metal
    /// Heights of the part's two flat faces (z, millimeters): +Z points towards the back.
    public var bottom: Double
    public var top: Double
    /// Added to the arbor's angle to turn the part's own frame into place. 0 for wheels and
    /// pinions, whose meshing is set by the arbor's phase; a hand uses it to point at 12 when
    /// its arbor is at the top of its turn (`Hand.part`); the escape wheel, to rest its teeth on
    /// the pallet stones (`Escapement.wheelMounting`).
    public var mountingAngle: Double

    public init(_ name: String, on arbor: Arbor, _ shape: Shape, _ metal: Metal,
                from bottom: Double, to top: Double, mountingAngle: Double = 0) {
        precondition(top > bottom, "\(name): top must be above bottom")
        self.name = name
        self.arbor = arbor
        self.shape = shape
        self.metal = metal
        self.bottom = bottom
        self.top = top
        self.mountingAngle = mountingAngle
    }

    public var thickness: Double { top - bottom }
}

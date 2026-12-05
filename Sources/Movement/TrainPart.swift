/// One solid piece of the going train, fixed to an arbor and turning with it: a wheel, a pinion,
/// the barrel's drum, or the arbor itself. Placed by its arbor's axis (`GoingTrain.axis(of:)`)
/// and its height along that axis.
public struct TrainPart: Sendable {
    public enum Shape: Sendable, Equatable {
        case toothed(WheelSpec)
        /// A plain disc or cylinder, with an optional hole (radius 0 for none).
        case round(radius: Double, holeRadius: Double)
    }

    /// Wheels and the barrel are brass (gilded on the 6497); pinions and arbors are steel.
    public enum Metal: Sendable {
        case brass, steel
    }

    public var name: String
    public var arbor: Arbor
    public var shape: Shape
    public var metal: Metal
    /// Heights of the part's two flat faces (z, millimeters): +Z points towards the back.
    public var bottom: Double
    public var top: Double

    public init(_ name: String, on arbor: Arbor, _ shape: Shape, _ metal: Metal,
                from bottom: Double, to top: Double) {
        precondition(top > bottom, "\(name): top must be above bottom")
        self.name = name
        self.arbor = arbor
        self.shape = shape
        self.metal = metal
        self.bottom = bottom
        self.top = top
    }

    public var thickness: Double { top - bottom }
}

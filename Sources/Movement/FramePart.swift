/// A fixed part of the frame: the main plate, a bridge or the balance cock. It doesn't move, so it
/// is placed directly in the plate's frame. Its shape is a stack of **slabs**, each a flat region
/// (`FlatRegion`) between two heights: a plate's sinks (pockets for the wheels) and a bridge's
/// steps are where one slab's region is smaller than the next.
public struct FramePart: Sendable {
    public struct Slab: Sendable {
        public var region: FlatRegion
        /// Heights of its two flat faces (z, millimeters): +Z points towards the back.
        public var bottom: Double
        public var top: Double

        public init(_ region: FlatRegion, from bottom: Double, to top: Double) {
            precondition(top > bottom, "slab: top must be above bottom")
            self.region = region
            self.bottom = bottom
            self.top = top
        }
    }

    public var name: String
    public var slabs: [Slab]
    public var metal: TrainPart.Metal

    public init(_ name: String, _ slabs: [Slab], _ metal: TrainPart.Metal = .brass) {
        self.name = name
        self.slabs = slabs
        self.metal = metal
    }

    /// Whether any slab holds `p` at height `z` (faces excluded).
    public func contains(_ p: SIMD2<Double>, atHeight z: Double) -> Bool {
        slabs.contains { $0.bottom < z && z < $0.top && $0.region.contains(p) }
    }
}

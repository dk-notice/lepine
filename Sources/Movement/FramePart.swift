/// A fixed part of the frame: the main plate, a bridge, the balance cock (brass on the 6497), or a
/// fitting set in them: a jewel (ruby), a screw or a shock setting (steel). It doesn't move, so it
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

    /// A region cut out of a part between two heights: a hole, a relief under a bridge, a recess
    /// or a screw's sink in its top.
    public struct Cut: Sendable {
        public var region: FlatRegion
        public var bottom: Double
        public var top: Double

        public init(_ region: FlatRegion, from bottom: Double, to top: Double) {
            self.region = region
            self.bottom = bottom
            self.top = top
        }
    }

    public var name: String
    public var slabs: [Slab]
    public var metal: TrainPart.Metal

    public init(_ name: String, _ slabs: [Slab], metal: TrainPart.Metal = .brass) {
        self.name = name
        self.slabs = slabs
        self.metal = metal
    }

    /// `outline` between `bottom` and `top`, less the cuts: one slab between each pair of heights
    /// where a cut starts or ends, each the outline less every cut spanning it.
    public init(_ name: String, outline: FlatRegion, from bottom: Double, to top: Double, cutting cuts: [Cut],
                metal: TrainPart.Metal = .brass) {
        let levels = Set([bottom, top] + cuts.flatMap { [$0.bottom, $0.top] }.filter { $0 > bottom && $0 < top })
            .sorted()
        let slabs = zip(levels, levels.dropFirst()).map { lower, upper in
            let spanning = cuts.filter { $0.bottom <= lower && $0.top >= upper }.map(\.region)
            return Slab(spanning.isEmpty ? outline : .subtracting(outline, .union(spanning)), from: lower, to: upper)
        }
        self.init(name, slabs, metal: metal)
    }
}

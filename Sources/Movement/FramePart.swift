/// A fixed part of the frame: the main plate, a bridge, the balance cock (brass on the 6497, drawn rhodium-plated), or a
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

    /// A round part as if turned on a lathe: its cross-section a stack of **rings** about `axis`
    /// (in the root frame), each ring's bottom the previous ring's top. Drawn by spinning the
    /// cross-section round the axis, which gives one closed surface. A part stacked from slabs
    /// has faces inside it where two slabs meet: never seen on metal, but a clear part's tracing
    /// treats each as the edge of the ruby (step 12-2), so clear parts are turned.
    public struct Turning: Sendable {
        public struct Ring: Sendable {
            /// Radii of its hole (0 for none) and its outside, millimeters.
            public var inner: Double
            public var outer: Double
            public var bottom: Double
            public var top: Double

            public init(inner: Double, outer: Double, from bottom: Double, to top: Double) {
                self.inner = inner
                self.outer = outer
                self.bottom = bottom
                self.top = top
            }
        }

        public var axis: SIMD2<Double>
        public var rings: [Ring]
    }

    public var name: String
    /// Set only in the initializers: a turned part's slabs are its rings (`turning`).
    public private(set) var slabs: [Slab]
    public var metal: TrainPart.Metal
    /// Set for a turned part (`init(_:turnedAbout:rings:metal:)`), whose slabs are its rings;
    /// set only there, so the rings drawn and the slabs tested stay one shape.
    public private(set) var turning: Turning?
    /// For a fixed wheel (the winding works' ratchet and crown wheels): its center, in the root
    /// frame, where a circular finish is centered. Nil for anything else.
    public var wheelCenter: SIMD2<Double>?

    public init(_ name: String, _ slabs: [Slab], metal: TrainPart.Metal = .brass) {
        self.name = name
        self.slabs = slabs
        self.metal = metal
    }

    /// `outline` between `bottom` and `top`, less the cuts: one slab between each pair of heights
    /// where a cut starts or ends, each the outline less every cut spanning it.
    public init(_ name: String, outline: FlatRegion, from bottom: Double, to top: Double, cutting cuts: [Cut],
                metal: TrainPart.Metal = .brass) {
        // Rounded to a nanometer, so two cuts meant to meet at one height (1.96 − 0.15 and 1.81)
        // don't leave a sliver of a slab between them.
        func rounded(_ z: Double) -> Double { (z * 1e6).rounded() / 1e6 }
        let inside = cuts.flatMap { [rounded($0.bottom), rounded($0.top)] }.filter { $0 > bottom && $0 < top }
        let levels = Set([bottom, top] + inside).sorted()
        let slabs = zip(levels, levels.dropFirst()).map { lower, upper in
            let spanning = cuts.filter { rounded($0.bottom) <= lower && rounded($0.top) >= upper }.map(\.region)
            return Slab(spanning.isEmpty ? outline : .subtracting(outline, .union(spanning)), from: lower, to: upper)
        }
        self.init(name, slabs, metal: metal)
    }

    /// A turned part: one slab per ring (a disc, or a disc less its hole), so everything that
    /// reads slabs sees the same shape the lathe draws.
    public init(_ name: String, turnedAbout axis: SIMD2<Double>, rings: [Turning.Ring], metal: TrainPart.Metal) {
        precondition(!rings.isEmpty, "\(name): a turned part needs a ring")
        for (lower, upper) in zip(rings, rings.dropFirst()) {
            precondition(lower.top == upper.bottom, "\(name): each ring must start where the one below ends")
            precondition(upper.inner < lower.outer && lower.inner < upper.outer,
                         "\(name): neighboring rings must overlap, or the part falls into pieces")
        }
        for ring in rings {
            precondition(ring.inner >= 0 && ring.outer > ring.inner, "\(name): a ring must be wider than its hole")
        }
        let slabs = rings.map { ring in
            Slab(ring.inner > 0 ? .subtracting(.disc(axis, ring.outer), .disc(axis, ring.inner)) : .disc(axis, ring.outer),
                 from: ring.bottom, to: ring.top)
        }
        self.init(name, slabs, metal: metal)
        turning = Turning(axis: axis, rings: rings)
    }
}

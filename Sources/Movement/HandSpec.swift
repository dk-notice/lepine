/// The measurements of one hand: what the Geometry module needs to build its outline. Lengths in
/// millimeters, along the hand from its arbor's axis.
///
/// A Breguet hand (the style chosen, owner 2026-12-04) is a slim shaft from a round hub to a
/// hollow ring (the "moon"), then a short spear to the tip. Without a ring the shaft tapers
/// straight to the tip, as a needle; a tail (counterweight) can reach back past the hub.
public struct HandSpec: Sendable, Equatable {
    /// The hollow ring near the tip.
    public struct Ring: Sendable, Equatable {
        /// Distance of the ring's center from the axis.
        public var center: Double
        public var outerRadius: Double
        public var innerRadius: Double
    }

    /// The counterweight behind the hub: a bar of this width with a rounded end.
    public struct Tail: Sendable, Equatable {
        /// From the axis to the center of the rounded end.
        public var length: Double
        public var width: Double
    }

    /// From the axis to the tip.
    public var length: Double
    public var hubRadius: Double
    /// The hole where the hand fits over a pipe that carries on through it; 0 for a solid hub.
    public var holeRadius: Double
    public var shaftWidth: Double
    /// The shaft's width where it meets the ring; unused without one.
    public var shaftWidthAtRing: Double
    public var ring: Ring?
    /// Half the width of the spear where its edges, extended, cross the ring's center line.
    public var spearHalfWidth: Double
    public var tail: Tail?
    public var thickness: Double
}

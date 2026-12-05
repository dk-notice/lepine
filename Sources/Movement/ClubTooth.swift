import Foundation

/// The profile of an escape-wheel tooth in the Swiss lever escapement: a slim tooth leaning the
/// way the wheel turns, with a widened tip, the "club". Terms: `docs/how-it-works.md`.
///
/// Going round the tooth the way its outline runs (counterclockwise): up the **locking face**
/// from its foot to the **heel**, the leading corner, which comes to rest against a pallet stone's
/// locking face; along the club's **impulse face** to the **toe**, the tooth's outermost point; a
/// short **lip** under the toe; then down the long **back** to the gullet, the rounded hollow
/// between this tooth and the next.
///
/// Each point is given by its angle from the toe and its distance from the axis. Angles are
/// counterclockwise seen from the back; the wheel turns clockwise, so the heel (at a smaller angle
/// than the toe) leads.
public struct ClubTooth: Sendable, Equatable {
    public struct Point: Sendable, Equatable {
        /// From the toe, radians, counterclockwise.
        public var angle: Double
        /// From the wheel's axis, millimeters.
        public var radius: Double

        public init(degrees: Double, radius: Double) {
            self.angle = degrees * .pi / 180
            self.radius = radius
        }
    }

    public var foot, heel, toe, lip, backTop, backFoot: Point
    /// The deepest point of the gullet; the gullet runs as one circular arc from this tooth's
    /// back foot through here to the next tooth's foot.
    public var gulletBottom: Point

    /// The tooth above its gullet, in outline order: foot, heel, toe, lip, back top, back foot.
    public var tip: [Point] { [foot, heel, toe, lip, backTop, backFoot] }

    /// The ETA 6497's escape-wheel tooth, measured from the GrabCAD model's escape wheel (part 69
    /// in `scripts/measure-cad.py`'s list, read off its outline at z −1.25).
    public static let eta6497 = ClubTooth(
        foot: Point(degrees: -0.56, radius: 2.706),
        heel: Point(degrees: -4.87, radius: 3.182),
        toe: Point(degrees: 0, radius: 3.25),
        lip: Point(degrees: 0.52, radius: 3.186),
        backTop: Point(degrees: -1.66, radius: 3.125),
        backFoot: Point(degrees: 11.90, radius: 2.559),
        gulletBottom: Point(degrees: 16.38, radius: 2.50))
}

import Foundation


/// The dial as numbers: its style, heights and the layout of its printing. Fixed to the main
/// plate, so it has no arbor and never turns. Geometry builds its shapes (`DialShape`).
///
/// Every size here is chosen, not measured: the GrabCAD model has no dial. It is laid out round
/// the hands as they are: the minute hand's tip (16 mm) ends in the middle of the minute track,
/// the seconds hand's (3.6 mm) on the subdial's ticks.
///
/// Positions are given as seen from the dial side, the way a dial is read: `u` to the right, `v`
/// up (towards 12 and the crown). Seen from the dial, +X runs to the left, so the world point is
/// (−u, v) (`worldPoint(u:v:)`).
public enum Dial {
    /// Which dial is drawn (owner, 2026-12-04): a chapter ring with an open middle, so the motion
    /// works stay in view; a full dial; or none.
    public enum Style: String, CaseIterable, Sendable {
        case ring, full, none
    }

    public static let defaultStyle = Style.ring

    /// The dial plate's faces (z, mm). It fits between the motion works (lowest face −2.3) and
    /// the seconds hand (its face nearest the dial, −2.97); its front, the side that is read, faces −Z.
    public static let back = -2.45
    public static let front = -2.80
    /// The printing is a thin raised layer on the front, kept well clear of the seconds hand.
    public static let printingThickness = 0.03
    public static var printingFront: Double { front - printingThickness }

    /// The movement's Ø 36.6 mm (ETA 6497 technical data): the dial covers it exactly.
    public static let outerRadius = 18.3
    /// The full dial's hole for the hour wheel's pipe (radius 0.95), with 0.1 mm to spare; and
    /// the chapter ring's open middle, which the motion works show through.
    public static let centerHoleRadius = 1.05
    public static let chapterRingInnerRadius = 12.6

    /// The small-seconds subdial, round the fourth arbor (`GoingTrain.axis(of: .fourth)`, at
    /// (0, −10.25), which is (0, −10.25) seen from the dial too). In the ring dial it is a small
    /// ring of its own, joined to the chapter ring where they overlap.
    public static let subdialCenter = SIMD2<Double>(0, -10.25)
    public static let subdialOuterRadius = 3.9
    /// The full dial's hole for the fourth arbor (radius 0.28); the ring dial's open subdial.
    public static let fourthHoleRadius = 0.45
    public static let subdialInnerRadius = 2.2

    /// The railway minute track: two thin circles with a tick for every minute between them.
    public static let trackInnerRadius = 15.5
    public static let trackOuterRadius = 16.5
    public static let trackLineWidth = 0.08
    public static let minuteTickWidth = 0.08
    /// Every fifth minute (each hour) gets a wider tick.
    public static let hourTickWidth = 0.22

    /// Roman hour numerals, "IIII" as watch dials traditionally write four, and none at 6, where
    /// the subdial sits. Each stands radially, its foot towards the center.
    public static let hourNumerals: [(hour: Int, text: String)] = [
        (12, "XII"), (1, "I"), (2, "II"), (3, "III"), (4, "IIII"), (5, "V"),
        (7, "VII"), (8, "VIII"), (9, "IX"), (10, "X"), (11, "XI"),
    ]
    /// Radius of the numerals' foot and their cap height.
    public static let hourNumeralFootRadius = 12.95
    public static let hourNumeralHeight = 2.2

    /// The subdial's track and ticks, one a second, every fifth longer and wider.
    public static let subdialTrackRadius = 3.75
    public static let secondTickInnerRadius = 3.35
    public static let fiveSecondTickInnerRadius = 3.05
    /// Upright Arabic numerals every 10 seconds, centered on this radius.
    public static let secondNumerals = [10, 20, 30, 40, 50, 60]
    public static let secondNumeralRadius = 2.62
    public static let secondNumeralHeight = 0.5

    /// Seen from the dial, clockwise from 12: where a hand pointing at `angle` points, as (u, v).
    public static func direction(clockwiseFromTwelve angle: Double) -> SIMD2<Double> {
        SIMD2(sin(angle), cos(angle))
    }

    /// The world XY point of a point seen from the dial.
    public static func worldPoint(u: Double, v: Double) -> SIMD2<Double> {
        SIMD2(-u, v)
    }
}

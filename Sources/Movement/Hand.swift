import Foundation

/// The three hands: hour, minute and small seconds. Each rides on an arbor and turns with it, so
/// it shows exactly what the gear train says: nothing here reads a clock or sums time.
///
/// **Dial layout.** 12 o'clock points towards the crown, +Y, and the small seconds sit at 6,
/// round the fourth arbor at (0, −10.25): the open-face pocket-watch layout (owner, 2026-12-04).
///
/// **Heights.** The hands are on the dial side, below the motion works. Each sits at the end of
/// the pipe or arbor that carries it, measured from the GrabCAD model: the hour wheel's pipe ends
/// at z −3.55, the cannon pinion's at −3.93, the fourth arbor at −2.99. The minute hand sits 0.31 mm
/// further out from the plate than the hour hand, so they pass without touching.
///
/// **Sizes** are chosen, not measured (the model has no hands), for a dial about the
/// movement's Ø 36.6 mm: the minute hand reaches 16 mm, the hour hand 11 mm, about two thirds of
/// it, and the seconds hand 3.6 mm, inside a subdial round the fourth arbor.
public enum Hand: CaseIterable, Sendable {
    case hour, minute, seconds

    public var arbor: Arbor {
        switch self {
        case .hour: .hourWheel
        case .minute: .center
        case .seconds: .fourth
        }
    }

    public var spec: HandSpec {
        switch self {
        case .hour:
            // Fits over the cannon pinion's pipe (radius 0.565), which carries on to the minute hand.
            HandSpec(length: 11, hubRadius: 1.25, holeRadius: 0.6, shaftWidth: 0.6, shaftWidthAtRing: 0.42,
                     ring: .init(center: 8, outerRadius: 1.25, innerRadius: 0.8), spearHalfWidth: 0.4,
                     tail: nil, thickness: 0.1)
        case .minute:
            HandSpec(length: 16, hubRadius: 1, holeRadius: 0, shaftWidth: 0.5, shaftWidthAtRing: 0.32,
                     ring: .init(center: 12.4, outerRadius: 0.95, innerRadius: 0.6), spearHalfWidth: 0.3,
                     tail: nil, thickness: 0.1)
        case .seconds:
            HandSpec(length: 3.6, hubRadius: 0.35, holeRadius: 0, shaftWidth: 0.16, shaftWidthAtRing: 0,
                     ring: nil, spearHalfWidth: 0, tail: .init(length: 1, width: 0.16), thickness: 0.08)
        }
    }

    /// Heights of the hand's two faces (z, millimeters): each covers the end of its pipe or
    /// arbor by a little, so no end face shows through.
    var heights: (bottom: Double, top: Double) {
        switch self {
        case .hour: (-3.57, -3.47)
        case .minute: (-3.98, -3.88)
        case .seconds: (-3.05, -2.97)
        }
    }

    /// The hand as a part on its arbor, for a calibre whose dial has 12 o'clock `dialAngle`
    /// counterclockwise from +Y, seen from the back (0 for the 6497). A hand's outline points
    /// along +X (`HandShape`); it is mounted a quarter turn on, plus the dial's angle, less the
    /// arbor's phase, so it points at 12 when its arbor is at the top of its turn.
    public func part(in train: GearTrain, dialAngle: Double) -> TrainPart {
        TrainPart("\(self) hand", on: arbor, .hand(spec), .bluedSteel, from: heights.bottom, to: heights.top,
                  mountingAngle: .pi / 2 + dialAngle - train.phase(of: arbor))
    }

    /// The 6497's.
    public var part: TrainPart { part(in: ETA6497.train, dialAngle: 0) }

    public static let parts: [TrainPart] = allCases.map(\.part)

    /// Where the hand points, clockwise from 12 o'clock seen from the dial, in radians
    /// (0 ..< 2π). Its arbor turns counterclockwise seen from the back, which is clockwise from
    /// the dial.
    public func angle(at time: WatchTime, in calibre: Calibre) -> Double {
        angle(at: time, train: calibre.train, escapement: calibre.escapement)
    }

    /// The 6497's.
    public func angle(at time: WatchTime) -> Double { angle(at: time, train: ETA6497.train, escapement: ETA6497.escapement) }

    private func angle(at time: WatchTime, train: GearTrain, escapement: LeverEscapement) -> Double {
        let turned = train.angle(of: arbor, beats: escapement.trainBeats(at: time)) - train.phase(of: arbor)
        var wrapped = turned.truncatingRemainder(dividingBy: 2 * .pi)
        if wrapped < 0 { wrapped += 2 * .pi }
        // A rounding error just below 0 would otherwise come back as exactly 2π.
        return wrapped < 2 * .pi ? wrapped : 0
    }
}

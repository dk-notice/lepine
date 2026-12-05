import Foundation

/// The jewels: synthetic rubies the arbors' pivots turn in, set in the plate, the bridges and the
/// balance's shock settings. Ruby is hard and smooth, so a steel pivot turning in it wears
/// neither. A **hole jewel** is a ring the pivot passes through; its **oil sink**, a cup in the
/// face away from the wheel, holds a drop of oil against the pivot. At each end of the balance
/// staff a **cap jewel**, a flat disc, sits just beyond the hole jewel and takes the pivot's end
/// (`ShockSettings`).
///
/// ETA's CT 6497-2 counts 17 jewels: these 14, the impulse pin (`Balance`) and the two pallet
/// stones (`PalletFork`).
///
/// **Sources.** Radii and heights measured from the GrabCAD model (parts 19, 20, 22, 66 above;
/// 51, 52, 54, 55 below; 53 and 57 for the pallet arbor; 5, 76, 11 and 12 for the balance). The
/// holes are this model's own: each arbor here is one cylinder to its end, not a thin pivot, so
/// a hole is the arbor's radius plus 0.02 mm (the model's are 0.075 to 0.325 mm).
public enum Jewels {
    public struct Jewel: Sendable {
        public enum Kind: Sendable {
            /// A ring, its oil sink in the face towards the back (+Z) or the dial.
            case hole(radius: Double, oilSinkTowardsBack: Bool)
            /// A disc beyond a hole jewel, its outer face towards the back (+Z) or the dial.
            case cap(outwardTowardsBack: Bool)
        }

        public var name: String
        public var arbor: Arbor
        public var kind: Kind
        public var radius: Double
        public var bottom: Double
        public var top: Double

        public var holeRadius: Double {
            if case .hole(let radius, _) = kind { radius } else { 0 }
        }

        /// A ring (or a disc, for a cap jewel) with its outer edge chamfered on the outward face,
        /// and the oil sink as two steps narrowing towards the hole, which reads as a cone.
        public var part: FramePart {
            let axis = Watch.axis(of: arbor)
            let edge = FlatRegion.subtracting(.disc(axis, radius + 1), .disc(axis, radius - 0.04))
            var cuts: [FramePart.Cut]
            switch kind {
            case .hole(let hole, let towardsBack):
                let sink = max(0.7 * radius, hole + 0.1), depth = 0.12
                let outer = FlatRegion.disc(axis, sink), inner = FlatRegion.disc(axis, (sink + hole) / 2)
                cuts = [FramePart.Cut(.disc(axis, hole), from: bottom, to: top)]
                cuts += towardsBack
                    ? [.init(outer, from: top - depth / 2, to: top), .init(inner, from: top - depth, to: top),
                       .init(edge, from: top - 0.04, to: top)]
                    : [.init(outer, from: bottom, to: bottom + depth / 2), .init(inner, from: bottom, to: bottom + depth),
                       .init(edge, from: bottom, to: bottom + 0.04)]
            case .cap(let towardsBack):
                cuts = towardsBack ? [.init(edge, from: top - 0.04, to: top)] : [.init(edge, from: bottom, to: bottom + 0.04)]
            }
            return FramePart(name, outline: .disc(axis, radius), from: bottom, to: top, cutting: cuts, metal: .ruby)
        }
    }

    public static let all: [Jewel] = [
        Jewel(name: "center jewel, lower", arbor: .center, kind: .hole(radius: 0.62, oilSinkTowardsBack: false),
              radius: 1.0, bottom: -1.15, top: -0.72),
        Jewel(name: "center jewel, upper", arbor: .center, kind: .hole(radius: 0.62, oilSinkTowardsBack: true),
              radius: 1.25, bottom: 1.32, top: 1.77),
        Jewel(name: "third jewel, lower", arbor: .third, kind: .hole(radius: 0.30, oilSinkTowardsBack: false),
              radius: 0.6, bottom: -1.99, top: -1.67),
        Jewel(name: "third jewel, upper", arbor: .third, kind: .hole(radius: 0.30, oilSinkTowardsBack: true),
              radius: 1.0, bottom: 1.32, top: 1.77),
        Jewel(name: "fourth jewel, lower", arbor: .fourth, kind: .hole(radius: 0.30, oilSinkTowardsBack: false),
              radius: 0.6, bottom: -1.99, top: -1.67),
        Jewel(name: "fourth jewel, upper", arbor: .fourth, kind: .hole(radius: 0.30, oilSinkTowardsBack: true),
              radius: 1.0, bottom: 1.34, top: 1.69),
        Jewel(name: "escape jewel, lower", arbor: .escape, kind: .hole(radius: 0.155, oilSinkTowardsBack: false),
              radius: 0.6, bottom: -1.99, top: -1.67),
        Jewel(name: "escape jewel, upper", arbor: .escape, kind: .hole(radius: 0.155, oilSinkTowardsBack: true),
              radius: 0.9, bottom: 1.32, top: 1.67),
        Jewel(name: "pallet jewel, lower", arbor: .palletFork, kind: .hole(radius: 0.22, oilSinkTowardsBack: false),
              radius: 0.5, bottom: -2.15, top: -1.80),
        Jewel(name: "pallet jewel, upper", arbor: .palletFork, kind: .hole(radius: 0.22, oilSinkTowardsBack: true),
              radius: 0.5, bottom: -0.80, top: -0.50),
        // The balance's, in its shock settings. The model's lower cap jewel reaches 0.05 mm into
        // the pivot's end; here it stops at the pivot (−2.05).
        Jewel(name: "balance cap jewel, lower", arbor: .balance, kind: .cap(outwardTowardsBack: false), radius: 0.8, bottom: -2.15, top: -2.06),
        Jewel(name: "balance jewel, lower", arbor: .balance, kind: .hole(radius: 0.125, oilSinkTowardsBack: false),
              radius: 0.45, bottom: -1.97, top: -1.70),
        Jewel(name: "balance jewel, upper", arbor: .balance, kind: .hole(radius: 0.125, oilSinkTowardsBack: true),
              radius: 0.5, bottom: 1.0, top: 1.2),
        Jewel(name: "balance cap jewel, upper", arbor: .balance, kind: .cap(outwardTowardsBack: true), radius: 0.615, bottom: 1.25, top: 1.45),
    ]

    public static let parts: [FramePart] = all.map(\.part)
}

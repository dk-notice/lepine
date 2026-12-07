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
        /// and the oil sink as two steps narrowing towards the hole, which reads as a cone. Turned
        /// (`FramePart.Turning`), so the ray-traced ruby has no faces inside it.
        public var part: FramePart {
            // Each cut is a depth into the jewel from its outward face (oil sink, or chamfer),
            // with the hole radius it leaves there, or the chamfer's 0.04 mm off the outside.
            var holes: [(radius: Double, depth: Double)] = []
            let chamferDepth = 0.04, chamferWidth = 0.04
            let outwardTowardsBack: Bool
            switch kind {
            case .hole(let hole, let towardsBack):
                let sink = max(0.7 * radius, hole + 0.1), depth = 0.12
                holes = [(hole, top - bottom), ((sink + hole) / 2, depth), (sink, depth / 2)]
                outwardTowardsBack = towardsBack
            case .cap(let towardsBack):
                outwardTowardsBack = towardsBack
            }
            // Heights where the shape steps, counted in from the outward face, rounded to a
            // nanometer as `FramePart.init(_:outline:from:to:cutting:)` does; a cut deeper than the
            // jewel goes through it.
            func rounded(_ z: Double) -> Double { (z * 1e6).rounded() / 1e6 }
            let thickness = rounded(top - bottom)
            let depths = Set(([0, top - bottom, chamferDepth] + holes.map(\.depth)).map(rounded))
                .filter { $0 <= thickness }.sorted()
            var rings = zip(depths, depths.dropFirst()).map { near, far -> FramePart.Turning.Ring in
                let inner = holes.filter { rounded($0.depth) >= far }.map(\.radius).max() ?? 0
                let outer = rounded(chamferDepth) >= far ? radius - chamferWidth : radius
                return outwardTowardsBack ? .init(inner: inner, outer: outer, from: top - far, to: top - near)
                                          : .init(inner: inner, outer: outer, from: bottom + near, to: bottom + far)
            }
            if outwardTowardsBack { rings.reverse() }
            // Ends exactly at the jewel's faces, so rounding never moves them.
            rings[0].bottom = bottom
            rings[rings.count - 1].top = top
            for i in 1..<rings.count { rings[i].bottom = rings[i - 1].top }
            return FramePart(name, turnedAbout: Watch.axis(of: arbor), rings: rings, metal: .ruby)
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
        // the pivot's end; here it stops 0.01 mm short of the pivot's end (−2.05).
        Jewel(name: "balance cap jewel, lower", arbor: .balance, kind: .cap(outwardTowardsBack: false), radius: 0.8, bottom: -2.15, top: -2.06),
        Jewel(name: "balance jewel, lower", arbor: .balance, kind: .hole(radius: 0.125, oilSinkTowardsBack: false),
              radius: 0.45, bottom: -1.97, top: -1.70),
        Jewel(name: "balance jewel, upper", arbor: .balance, kind: .hole(radius: 0.125, oilSinkTowardsBack: true),
              radius: 0.5, bottom: 1.0, top: 1.2),
        Jewel(name: "balance cap jewel, upper", arbor: .balance, kind: .cap(outwardTowardsBack: true), radius: 0.615, bottom: 1.25, top: 1.45),
    ]

    public static let parts: [FramePart] = all.map(\.part)
}

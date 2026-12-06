import Foundation

/// The screws that hold the bridges to the main plate (ETA's parts list: three for the barrel
/// bridge, two for the train-wheel bridge, one for the balance cock, two for the pallet bridge),
/// and the winding works' three: the ratchet, crown-wheel and click screws.
/// Each head sits in a **screw sink**, a round pocket in its bridge's back, most of them
/// with a chamfer round the top (`Bridges` cuts them from `sinks(in:)`).
///
/// Only the head is drawn: the shank is hidden inside the bridge and plate. The heads are blued,
/// as on a decorated movement (step 7c-2).
///
/// **Sources.** Centers, head sizes and heights, slots and sinks measured from the GrabCAD model
/// (screws: parts 7, 8, 9, 27, 28, 2, 77 and 78; sinks: in the bridges, parts 65, 21, 33 and 58).
/// The slots' angles are chosen, as a watchmaker leaves them.
public enum Screws {
    public struct Screw: Sendable {
        public var name: String
        /// The `FramePart` name of the bridge (or wheel, or click) it holds.
        public var bridge: String
        public var center: SIMD2<Double>
        public var headRadius: Double
        /// The head's underside, on its sink's floor, and its top.
        public var bottom: Double
        public var top: Double
        public var slotDepth: Double
        public var slotWidth: Double
        public var slotAngle: Double
        public var sinkRadius: Double
        /// The chamfer round the sink's top edge, drawn as one step: its radius and floor.
        public var chamfer: (radius: Double, floor: Double)?

        /// The head: a disc with its top edge chamfered, the slot cut across it.
        public var part: FramePart {
            let direction = SIMD2(cos(slotAngle), sin(slotAngle)), across = SIMD2(-direction.y, direction.x)
            let half = headRadius + 0.1, w = slotWidth / 2
            let slot = FlatRegion.polygon([center - half * direction - w * across, center + half * direction - w * across,
                                           center + half * direction + w * across, center - half * direction + w * across])
            let edge = FlatRegion.subtracting(.disc(center, headRadius + 1), .disc(center, headRadius - 0.04))
            return FramePart(name, outline: .disc(center, headRadius), from: bottom, to: top, cutting: [
                FramePart.Cut(slot, from: top - slotDepth, to: top),
                FramePart.Cut(edge, from: top - 0.04, to: top),
            ], metal: .bluedSteel)
        }

        /// What it cuts from its bridge: the sink down to the head's underside, and the chamfer.
        var sink: [FramePart.Cut] {
            [FramePart.Cut(.disc(center, sinkRadius), from: bottom, to: .infinity)]
                + (chamfer.map { [FramePart.Cut(.disc(center, $0.radius), from: $0.floor, to: .infinity)] } ?? [])
        }
    }

    static func degrees(_ d: Double) -> Double { d * Double.pi / 180 }

    public static let all: [Screw] = {
        // Barrel bridge: heads 1.2 mm, 0.8 to 1.8, slots 0.5 deep, sinks 1.25 with a chamfer to
        // 1.4 at the bridge's back (1.95).
        let barrel = [([-6.760, 14.668], 35.0), ([8.406, 11.401], -20.0), ([-11.827, -7.953], 70.0)]
            .enumerated().map { k, s in
                Screw(name: "barrel-bridge screw \(k + 1)", bridge: "barrel bridge", center: SIMD2(s.0[0], s.0[1]),
                      headRadius: 1.2, bottom: 0.8, top: 1.8, slotDepth: 0.5, slotWidth: 0.4, slotAngle: degrees(s.1),
                      sinkRadius: 1.25, chamfer: (1.4, 1.85))
            }
        // Train-wheel bridge: heads 1.0 to 1.6, slots 0.3 deep, chamfer to 1.5 at 1.96.
        let train = [([-8.460, -13.019], -50.0), ([7.269, -14.700], 15.0)].enumerated().map { k, s in
            Screw(name: "train-wheel-bridge screw \(k + 1)", bridge: "train-wheel bridge", center: SIMD2(s.0[0], s.0[1]),
                  headRadius: 1.2, bottom: 1.0, top: 1.6, slotDepth: 0.3, slotWidth: 0.4, slotAngle: degrees(s.1),
                  sinkRadius: 1.25, chamfer: (1.5, 1.78))
        }
        // Balance cock: head 0.5 to 1.1, chamfer to 1.4 at 1.25.
        let cock = Screw(name: "balance-cock screw", bridge: "balance cock", center: [15.525, 3.231],
                         headRadius: 1.2, bottom: 0.5, top: 1.1, slotDepth: 0.3, slotWidth: 0.4, slotAngle: degrees(80),
                         sinkRadius: 1.25, chamfer: (1.4, 1.175))
        // Pallet bridge: heads 0.95 mm, −0.65 to −0.30 (0.1 proud of the bridge), no chamfer.
        let pallet = [([6.983, -2.083], 60.0), ([13.163, -7.277], -35.0)].enumerated().map { k, s in
            Screw(name: "pallet-bridge screw \(k + 1)", bridge: "pallet bridge", center: SIMD2(s.0[0], s.0[1]),
                  headRadius: 0.95, bottom: -0.65, top: -0.30, slotDepth: 0.175, slotWidth: 0.2, slotAngle: degrees(s.1),
                  sinkRadius: 1.0, chamfer: nil)
        }
        // The winding works' (`WindingWorks`): the ratchet screw (head 1.45 mm, 1.75 to 2.0) and
        // the crown-wheel screw (1.45 mm, 1.55 to 1.85), each in a 1.5 mm sink in its wheel's
        // top; the click screw (1.25 mm, 1.7 to 2.04) on the click. Measured (parts 75, 60 and
        // 46); the model's heads are slotless domes, slotted here like the others.
        let winding = [
            Screw(name: "ratchet screw", bridge: "ratchet wheel", center: WindingWorks.ratchetCenter,
                  headRadius: 1.45, bottom: 1.75, top: 2.0, slotDepth: 0.12, slotWidth: 0.35, slotAngle: degrees(25),
                  sinkRadius: 1.5, chamfer: nil),
            Screw(name: "crown-wheel screw", bridge: "crown wheel", center: WindingWorks.crownWheelCenter,
                  headRadius: 1.45, bottom: 1.55, top: 1.85, slotDepth: 0.15, slotWidth: 0.35, slotAngle: degrees(-40),
                  sinkRadius: 1.5, chamfer: nil),
            Screw(name: "click screw", bridge: "click", center: [-12.35, -2.9],
                  headRadius: 1.25, bottom: 1.7, top: 2.04, slotDepth: 0.17, slotWidth: 0.35, slotAngle: degrees(100),
                  sinkRadius: 1.25, chamfer: nil),
        ]
        return barrel + train + [cock] + pallet + winding
    }()

    public static let parts: [FramePart] = all.map(\.part)

    /// The sinks for the screws of the bridge named `bridge`.
    static func sinks(in bridge: String) -> [FramePart.Cut] {
        all.filter { $0.bridge == bridge }.flatMap(\.sink)
    }
}

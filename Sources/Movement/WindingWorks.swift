import Foundation

/// The winding works on the barrel bridge: the **ratchet wheel**, squared onto the barrel arbor,
/// winds the mainspring when turned; the **crown wheel**, turned by the winding stem, drives it;
/// the **click**, a catch pressed by its **click spring**, rests in the ratchet's teeth so the
/// spring can't unwind backwards through them. Each wheel is held by a screw (`Screws`).
///
/// They turn only while the watch is wound, which isn't modeled, so they stand still and are
/// frame parts: shown and hidden with Movement → Frame, and checked by the frame's clearance tests.
/// (The barrel arbor drawn here turns with the drum, so the ratchet isn't on it: it sits on the
/// arbor's end, z 1.2.)
///
/// **Sources.** Measured from the GrabCAD model (parts 4, 25, 24 and 64 of its VRML export:
/// ratchet wheel, crown wheel, click, click spring) on height maps and circles sampled round each
/// wheel: tooth counts, the teeth's widths at several radii, heights, and the click's corners. No
/// published source gives the 6497's winding tooth counts; 56 and 35 are the model's.
public enum WindingWorks {
    static func degrees(_ d: Double) -> Double { d * Double.pi / 180 }
    static func polar(_ center: SIMD2<Double>, _ radius: Double, _ angle: Double) -> SIMD2<Double> {
        center + radius * SIMD2(cos(angle), sin(angle))
    }

    /// A wheel's teeth, as measured: the root circle between teeth, then each flank as
    /// (radius, half the tooth's width there in degrees) from root to tip. Symmetric, pointed
    /// teeth, like the train's. The model's ratchet and crown wheel touch where they mesh, so each
    /// flank is drawn 0.01 mm back from the measured one, leaving about 0.02 mm between them.
    struct Teeth {
        static let flankSetBack = 0.01

        var count: Int
        var root: Double
        var flank: [(radius: Double, halfWidth: Double)]
        var tip: Double { flank.last!.radius }
        var pitch: Double { 2 * Double.pi / Double(count) }

        /// The toothed outline round `center`, tooth k's middle at `phase + k × pitch`: one
        /// sector, from the center to the root on either side and up the flanks to the tip.
        func outline(center: SIMD2<Double>, phase: Double) -> FlatRegion {
            let half = flank.map { (radius: $0.radius, angle: max(WindingWorks.degrees($0.halfWidth) - Self.flankSetBack / $0.radius, 0)) }
            let up = half.map { WindingWorks.polar(.zero, $0.radius, -$0.angle) }
            let down = half.reversed().map { WindingWorks.polar(.zero, $0.radius, $0.angle) }
            let sector = [.zero, WindingWorks.polar(.zero, root, -pitch / 2)] + up + down
                + [WindingWorks.polar(.zero, root, pitch / 2)]
            return .toothed(center: center, count: count, phase: phase, tooth: sector)
        }
    }

    // MARK: - Ratchet and crown wheels

    /// On the barrel's axis, z 1.2 to 1.9, in the barrel bridge's 7.3 mm recess (measured).
    static var ratchetCenter: SIMD2<Double> { Bridges.axis(.barrel) }
    static let ratchetTeeth = Teeth(count: 56, root: 6.15, flank: [
        (6.2, 1.98), (6.3, 1.58), (6.5, 1.48), (6.6, 1.33), (6.7, 1.10), (6.8, 0.48), (6.865, 0),
    ])
    /// A tooth's middle 2.12° round from +X (measured): the model's, which puts a gap at the click.
    static let ratchetPhase = degrees(2.12)
    static let ratchetBottom = 1.2, ratchetTop = 1.9

    /// 11.1 mm from the center towards the crown, z 1.15 to 1.85, in its 4.6 mm recess (measured).
    static let crownWheelCenter: SIMD2<Double> = [0, 11.1]
    static let crownWheelTeeth = Teeth(count: 35, root: 3.76, flank: [
        (3.8, 3.5), (3.9, 2.65), (4.2, 2.4), (4.3, 2.2), (4.35, 1.95), (4.4, 1.55), (4.45, 0.9), (4.49, 0),
    ])
    static let crownWheelBottom = 1.15, crownWheelTop = 1.85

    /// The crown wheel's phase, from the ratchet's: turned so that, as the ratchet's gap stands
    /// off the line between their centers, the crown's tooth stands off it the other way by the
    /// ratio of their teeth, as two meshing wheels roll. (The model's is within 0.15° of this.)
    static var crownWheelPhase: Double {
        let line = atan2(crownWheelCenter.y - ratchetCenter.y, crownWheelCenter.x - ratchetCenter.x)
        let r = ratchetTeeth
        // How far the gap nearest the line stands off it.
        let gapOff = remainder(ratchetPhase + r.pitch / 2 - line, r.pitch)
        return line + Double.pi - gapOff * Double(r.count) / Double(crownWheelTeeth.count)
    }

    public static let ratchetWheel: FramePart = {
        var wheel = FramePart(
            "ratchet wheel", outline: ratchetTeeth.outline(center: ratchetCenter, phase: ratchetPhase),
            from: ratchetBottom, to: ratchetTop, cutting: Screws.sinks(in: "ratchet wheel"), metal: .steel)
        wheel.wheelCenter = ratchetCenter
        return wheel
    }()

    public static let crownWheel: FramePart = {
        var wheel = FramePart(
            "crown wheel", outline: crownWheelTeeth.outline(center: crownWheelCenter, phase: crownWheelPhase),
            from: crownWheelBottom, to: crownWheelTop, cutting: Screws.sinks(in: "crown wheel"), metal: .steel)
        wheel.wheelCenter = crownWheelCenter
        return wheel
    }()

    // MARK: - Click and click spring

    /// Where the click's finger rests: in the ratchet's gap at 243.2° round its axis (measured:
    /// the model's click finger, and a gap of the ratchet's phase).
    static let clickGapAngle = ratchetPhase + 37.5 * ratchetTeeth.pitch
    /// The finger reaches down to 6.3 mm (the ratchet's root is at 6.15), its sides 1.3° either
    /// side of the gap's middle, which leaves about 0.04 mm to each tooth.
    static let fingerDepth = 6.3, fingerHalfWidth = degrees(1.3)

    /// The click's body: a flat piece round its screw, with a tail to the lower left that the
    /// spring presses (corners measured), cut back from the ratchet's teeth; the finger, reaching
    /// from the body into the gap, is drawn from the ratchet's teeth rather than measured.
    static let clickBody = FlatRegion.polygon([
        [-13.85, -0.72], [-14.40, -1.20], [-14.80, -1.90], [-14.90, -2.95], [-14.00, -3.05], [-13.80, -3.50],
        [-14.10, -4.05], [-14.30, -4.55], [-13.95, -5.00], [-13.30, -5.40], [-12.60, -5.55], [-11.40, -5.35],
        [-10.55, -4.95], [-10.28, -4.50], [-10.40, -4.00], [-10.60, -3.50], [-11.00, -3.00], [-11.18, -2.50],
        [-11.18, -1.75], [-11.55, -1.62], [-12.20, -1.50],
    ])
    static let clickOutline: FlatRegion = {
        let g = clickGapAngle, w = fingerHalfWidth, c = ratchetCenter
        let finger = FlatRegion.polygon([
            polar(c, fingerDepth, g - w), polar(c, fingerDepth, g + w), polar(c, 7.3, g + w), polar(c, 7.3, g - w),
        ])
        let clear = FlatRegion.disc(c, ratchetTeeth.tip + 0.04)
        return .union([.subtracting(clickBody, clear), finger])
    }()
    static let clickBottom = 1.15, clickTop = 1.7

    public static let click = FramePart("click", outline: clickOutline, from: clickBottom, to: clickTop,
                                        cutting: Screws.sinks(in: "click"), metal: .steel)

    /// A wire bent round the click's screw, on an arc of radius 2.22 mm round (−12.1, −2.47), open between 202° and
    /// 243° where its end bears on the click's tail; in a groove under the click, z 0.95 to 1.15
    /// (measured: the wire's middle 0.15 mm wide).
    static let springCenter: SIMD2<Double> = [-12.1, -2.47]
    static func springArc(width: Double) -> FlatRegion {
        let r = 2.22, c = springCenter
        let open = FlatRegion.polygon([c, polar(c, 3, degrees(201.6)), polar(c, 3, degrees(222)), polar(c, 3, degrees(242.7))])
        return .subtracting(.subtracting(.disc(c, r + width / 2), .disc(c, r - width / 2)), open)
    }
    static let springBottom = 0.95, springTop = 1.15

    public static let clickSpring = FramePart("click spring", [FramePart.Slab(springArc(width: 0.15), from: springBottom, to: springTop)],
                                              metal: .steel)

    // MARK: - What they cut from the barrel bridge

    /// The click's recess, 0.05 mm round it and its screw's head, down to its underside (a little
    /// more beside the ratchet, where the click is cut back from its teeth: `.grown` underestimates
    /// there, under the ratchet's edge); and the spring's open groove, 0.03 mm wider than the wire.
    static var barrelBridgeCuts: [FramePart.Cut] {
        let screw = Screws.all.first { $0.bridge == "click" }!
        return [
            FramePart.Cut(.grown(.union([clickOutline, .disc(screw.center, screw.headRadius)]), by: 0.05),
                          from: clickBottom, to: .infinity),
            FramePart.Cut(springArc(width: 0.21), from: springBottom, to: .infinity),
        ]
    }

    public static let parts: [FramePart] = [ratchetWheel, crownWheel, click, clickSpring]
}

import Foundation
import Movement
import simd

/// The dial's shapes (`Dial`): the plate in each style, and the printing on its front (hour
/// numerals, minute track, the subdial's ticks and numerals), each built as flat outlines and
/// extruded. Meshes are centered on their own mid-height, like every part's: the plate between
/// `Dial.back` and `Dial.front`, the printing in front of it.
///
/// The printing is laid out as seen from the dial (`Dial.worldPoint(u:v:)`), then mirrored into
/// world coordinates, which reverses every loop: `oriented` sets the directions back.
public enum DialShape {
    static let maxArcStep = WheelShape.maxArcStep

    // MARK: Plate

    /// The plate's outline, or nil for no dial.
    /// `subdialCenter` is seen from the dial (`Dial`), round the calibre's seconds arbor
    /// (`Calibre.subdialCenter`).
    public static func plateOutline(for style: Dial.Style, subdialCenter: SIMD2<Double> = Dial.subdialCenter) -> Outline? {
        let rim = Outline.circle(radius: Dial.outerRadius, maxStep: maxArcStep)
        let subdial = Dial.worldPoint(u: subdialCenter.x, v: subdialCenter.y)
        switch style {
        case .none:
            return nil
        case .full:
            return oriented(Outline(outer: rim, holes: [
                Outline.circle(radius: Dial.centerHoleRadius, maxStep: maxArcStep),
                circle(center: subdial, radius: Dial.fourthHoleRadius),
            ]))
        case .ring:
            return oriented(Outline(outer: rim, holes: [
                chapterRingOpening(subdialCenter: subdial),
                circle(center: subdial, radius: Dial.subdialInnerRadius),
            ]))
        }
    }

    public static func plateMesh(for style: Dial.Style, subdialCenter: SIMD2<Double> = Dial.subdialCenter) -> Mesh? {
        plateOutline(for: style, subdialCenter: subdialCenter).map { Extrusion.mesh(of: $0, thickness: Dial.back - Dial.front) }
    }

    /// The ring dial's open middle: the disc inside the chapter ring, less the subdial ring that
    /// reaches into it. Walked counterclockwise round the opening: along the chapter ring's inner
    /// edge from one crossing with the subdial, the long way over 12, to the other, then back
    /// along the top of the subdial's rim.
    static func chapterRingOpening(subdialCenter c: SIMD2<Double>) -> [SIMD2<Double>] {
        let r = Dial.chapterRingInnerRadius, s = Dial.subdialOuterRadius
        precondition(c.x == 0 && abs(c.y) < r && abs(c.y) + s > r,
                     "dial: the subdial must sit below the center and cross the chapter ring's edge")
        // The two circles cross at the same height, symmetric about the Y axis.
        let y = (r * r - s * s + c.y * c.y) / (2 * c.y)
        let x = (r * r - y * y).squareRoot()
        let ringStart = atan2(y, x), ringEnd = atan2(y, -x) + 2 * .pi
        // The subdial's rim is walked clockwise, over its top, so its start angle is set above
        // its end.
        let subdialEnd = atan2(y - c.y, x)
        var subdialStart = atan2(y - c.y, -x)
        while subdialStart < subdialEnd { subdialStart += 2 * .pi }
        return arc(center: .zero, radius: r, from: ringStart, to: ringEnd)
            + arc(center: c, radius: s, from: subdialStart, to: subdialEnd).dropFirst().dropLast()
    }

    // MARK: Printing

    /// Everything printed on the dial, as one mesh: the same for both dial styles.
    public static func printingMesh(subdialCenter: SIMD2<Double> = Dial.subdialCenter) -> Mesh {
        var mesh = Mesh()
        for outline in printingOutlines(subdialCenter: subdialCenter) {
            mesh.append(Extrusion.mesh(of: outline, thickness: Dial.printingThickness))
        }
        return mesh
    }

    /// The printing's outlines, in world coordinates.
    public static func printingOutlines(subdialCenter: SIMD2<Double> = Dial.subdialCenter) -> [Outline] {
        var dialSide: [Outline] = []   // as seen from the dial: (u, v)

        // Railway minute track: two circles, a tick each minute, wider each hour.
        for radius in [Dial.trackInnerRadius, Dial.trackOuterRadius] {
            dialSide.append(annulus(center: .zero, radius: radius, width: Dial.trackLineWidth))
        }
        for minute in 0..<60 {
            dialSide.append(tick(center: .zero, angle: Double(minute) / 60 * 2 * .pi,
                                 from: Dial.trackInnerRadius, to: Dial.trackOuterRadius,
                                 width: minute % 5 == 0 ? Dial.hourTickWidth : Dial.minuteTickWidth))
        }

        for (hour, text) in Dial.hourNumerals {
            dialSide += hourNumeral(text, at: hour)
        }

        // Small-seconds subdial: its track, a tick each second, and upright numerals.
        let c = subdialCenter
        dialSide.append(annulus(center: c, radius: Dial.subdialTrackRadius, width: Dial.trackLineWidth))
        for second in 0..<60 {
            let isFifth = second % 5 == 0
            dialSide.append(tick(center: c, angle: Double(second) / 60 * 2 * .pi,
                                 from: isFifth ? Dial.fiveSecondTickInnerRadius : Dial.secondTickInnerRadius,
                                 to: Dial.subdialTrackRadius,
                                 width: isFifth ? Dial.hourTickWidth / 2 : Dial.minuteTickWidth / 2))
        }
        for number in Dial.secondNumerals {
            let middle = c + Dial.secondNumeralRadius
                * Dial.direction(clockwiseFromTwelve: Double(number) / 60 * 2 * .pi)
            dialSide += Lettering.outlines(of: String(number), capHeight: Dial.secondNumeralHeight).map {
                transformed($0) { middle + $0 - SIMD2(0, Dial.secondNumeralHeight / 2) }
            }
        }

        return dialSide.map(toWorld)
    }

    /// One hour numeral, in world coordinates, as `printingOutlines` places it.
    public static func hourNumeralOutlines(_ text: String, at hour: Int) -> [Outline] {
        hourNumeral(text, at: hour).map(toWorld)
    }

    /// An hour numeral seen from the dial, standing radially: its "up" points away from the
    /// center, its foot on `Dial.hourNumeralFootRadius`.
    static func hourNumeral(_ text: String, at hour: Int) -> [Outline] {
        let up = Dial.direction(clockwiseFromTwelve: Double(hour) / 12 * 2 * .pi)
        let right = SIMD2(up.y, -up.x)
        let foot = Dial.hourNumeralFootRadius * up
        return Lettering.outlines(of: text, capHeight: Dial.hourNumeralHeight).map {
            transformed($0) { foot + $0.x * right + $0.y * up }
        }
    }

    /// From the dial's view (u, v) to world XY: a mirror image, so the loops are turned back.
    static func toWorld(_ outline: Outline) -> Outline {
        oriented(transformed(outline) { Dial.worldPoint(u: $0.x, v: $0.y) })
    }

    // MARK: Shapes

    /// A thin ring of the given width round `radius`.
    static func annulus(center: SIMD2<Double>, radius: Double, width: Double) -> Outline {
        Outline(outer: circle(center: center, radius: radius + width / 2),
                holes: [circle(center: center, radius: radius - width / 2).reversed()])
    }

    /// A radial bar at `angle` (clockwise from 12, seen from the dial), between two radii.
    static func tick(center: SIMD2<Double>, angle: Double, from inner: Double, to outer: Double,
                     width: Double) -> Outline {
        let along = Dial.direction(clockwiseFromTwelve: angle)
        let across = SIMD2(along.y, -along.x) * (width / 2)
        return Outline(outer: [center + inner * along - across, center + outer * along - across,
                               center + outer * along + across, center + inner * along + across])
    }

    static func circle(center: SIMD2<Double>, radius: Double) -> [SIMD2<Double>] {
        Outline.circle(radius: radius, maxStep: maxArcStep).map { center + $0 }
    }

    /// Points along a circle from one angle to another (counterclockwise if `to` > `from`), both
    /// ends included.
    static func arc(center: SIMD2<Double>, radius: Double, from: Double, to: Double) -> [SIMD2<Double>] {
        let steps = max(1, Int((abs(to - from) / maxArcStep).rounded(.up)))
        return (0...steps).map { i in
            let a = from + (to - from) * Double(i) / Double(steps)
            return center + radius * SIMD2(cos(a), sin(a))
        }
    }

    static func transformed(_ outline: Outline, _ f: (SIMD2<Double>) -> SIMD2<Double>) -> Outline {
        Outline(outer: outline.outer.map(f), holes: outline.holes.map { $0.map(f) })
    }

    /// The outer boundary counterclockwise and the holes clockwise, whichever way they came.
    static func oriented(_ outline: Outline) -> Outline {
        Outline(outer: Lettering.counterclockwise(outline.outer),
                holes: outline.holes.map { Lettering.counterclockwise($0).reversed() })
    }
}

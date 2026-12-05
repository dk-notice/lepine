import CoreGraphics
import CoreText
import Foundation
import simd

/// Text as flat outlines, for printing on the dial: each glyph's curves, taken from a font
/// installed with macOS through Core Text, flattened into straight segments and sorted into
/// outer boundaries and holes (the inside of an "0" or a "6").
///
/// The font's shapes are used at run time only, the way any app draws text; nothing derived from
/// the font is stored in the repository.
public enum Lettering {
    /// A serif face shipped with every Mac (/System/Library/Fonts/Supplemental), in the style of a
    /// classic enamel dial's printing.
    public static let fontName = "Times New Roman"

    /// Straight segments per Bézier curve: enough that a 2 mm numeral's curves look round.
    static let segmentsPerCurve = 8

    /// The outlines of `text` set in one line: baseline on y = 0, centered on x = 0, scaled so
    /// a capital letter stands `capHeight` mm tall. Each outline is one glyph piece, its outer
    /// boundary counterclockwise and its holes clockwise (`Outline`).
    public static func outlines(of text: String, capHeight: Double) -> [Outline] {
        let font = CTFontCreateWithName(fontName as CFString, 100, nil)
        let scale = capHeight / Double(CTFontGetCapHeight(font))
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font]))
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)

        var contours: [[SIMD2<Double>]] = []
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = attributes[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            for (glyph, position) in zip(glyphs, positions) {
                var placement = CGAffineTransform(scaleX: scale, y: scale)
                    .translatedBy(x: position.x - width / 2, y: position.y)
                guard let path = CTFontCreatePathForGlyph(runFont, glyph, &placement) else { continue }
                contours += flatten(path)
            }
        }
        return group(contours)
    }

    /// A path's closed contours as point loops, curves cut into straight segments, without the
    /// repeated closing point.
    static func flatten(_ path: CGPath) -> [[SIMD2<Double>]] {
        var contours: [[SIMD2<Double>]] = []
        var current: [SIMD2<Double>] = []
        func finish() {
            if let first = current.first, let last = current.last, simd_distance(first, last) < 1e-9 {
                current.removeLast()
            }
            if current.count >= 3 { contours.append(current) }
            current = []
        }
        func add(_ p: SIMD2<Double>) {
            if let last = current.last, simd_distance(last, p) < 1e-9 { return }
            current.append(p)
        }
        func point(_ p: CGPoint) -> SIMD2<Double> { SIMD2(Double(p.x), Double(p.y)) }

        path.applyWithBlock { element in
            let e = element.pointee
            let start = current.last ?? .zero
            switch e.type {
            case .moveToPoint:
                finish()
                add(point(e.points[0]))
            case .addLineToPoint:
                add(point(e.points[0]))
            case .addQuadCurveToPoint:
                let c = point(e.points[0]), end = point(e.points[1])
                for i in 1...segmentsPerCurve {
                    let t = Double(i) / Double(segmentsPerCurve), s = 1 - t
                    add(s * s * start + 2 * s * t * c + t * t * end)
                }
            case .addCurveToPoint:
                let c1 = point(e.points[0]), c2 = point(e.points[1]), end = point(e.points[2])
                for i in 1...segmentsPerCurve {
                    let t = Double(i) / Double(segmentsPerCurve), s = 1 - t
                    add(s * s * s * start + 3 * s * s * t * c1 + 3 * s * t * t * c2 + t * t * t * end)
                }
            case .closeSubpath:
                finish()
            @unknown default:
                break
            }
        }
        finish()
        return contours
    }

    /// Sorts contours into outlines by nesting: a contour inside an even number of others is an
    /// outer boundary, inside an odd number a hole in the smallest boundary round it. Fonts wind
    /// their contours either way, so the direction is set here rather than trusted.
    static func group(_ contours: [[SIMD2<Double>]]) -> [Outline] {
        let areas = contours.map { abs(Outline.signedArea($0)) }
        func contains(_ outer: Int, _ inner: Int) -> Bool {
            outer != inner && areas[outer] > areas[inner] && isInside(contours[inner][0], contours[outer])
        }
        let depth = contours.indices.map { i in contours.indices.filter { contains($0, i) }.count }
        var outlines: [Int: Outline] = [:]
        for i in contours.indices where depth[i] % 2 == 0 {
            outlines[i] = Outline(outer: counterclockwise(contours[i]))
        }
        for i in contours.indices where depth[i] % 2 == 1 {
            let parent = contours.indices
                .filter { depth[$0] == depth[i] - 1 && contains($0, i) }
                .min { areas[$0] < areas[$1] }!
            outlines[parent]!.holes.append(counterclockwise(contours[i]).reversed())
        }
        return outlines.keys.sorted().map { outlines[$0]! }
    }

    static func counterclockwise(_ loop: [SIMD2<Double>]) -> [SIMD2<Double>] {
        Outline.signedArea(loop) >= 0 ? loop : loop.reversed()
    }

    /// Even-odd ray test: is `p` inside the closed loop?
    static func isInside(_ p: SIMD2<Double>, _ loop: [SIMD2<Double>]) -> Bool {
        var inside = false
        for i in loop.indices {
            let a = loop[i], b = loop[(i + 1) % loop.count]
            if (a.y > p.y) != (b.y > p.y), p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x) {
                inside.toggle()
            }
        }
        return inside
    }
}

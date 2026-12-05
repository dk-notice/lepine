import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The dial: solid, well-formed meshes; clear of every part that passes through it; printing
/// that sits on the plate and reads the right way round from the dial side.
@Suite struct DialShapeTests {
    static let plateStyles: [Dial.Style] = [.ring, .full]

    @Test func noDialHasNoPlate() {
        #expect(DialShape.plateOutline(for: .none) == nil)
    }

    @Test(arguments: plateStyles)
    func plateIsClosedAndHoldsItsOutlinesVolume(style: Dial.Style) throws {
        let outline = try #require(DialShape.plateOutline(for: style))
        let mesh = try #require(DialShape.plateMesh(for: style))
        let problems = MeshChecks.edgeProblems(mesh)
        #expect(problems.isEmpty, "\(problems.count) bad edges, e.g. \(problems.prefix(3))")
        let expected = outline.area * (Dial.back - Dial.front)
        #expect(expected > 0)
        #expect(abs(MeshChecks.volume(mesh) - expected) / expected < 1e-4)
    }

    /// Every piece of printing (each tick, line and glyph piece) is a closed solid with no
    /// zero-area triangles.
    @Test func printingIsClosedSolids() {
        let outlines = DialShape.printingOutlines()
        #expect(outlines.count > 120)  // 60 minute ticks and 60 second ticks alone
        for (n, outline) in outlines.enumerated() {
            let mesh = Extrusion.mesh(of: outline, thickness: Dial.printingThickness)
            let problems = MeshChecks.edgeProblems(mesh)
            #expect(problems.isEmpty, "piece \(n): \(problems.count) bad edges")
            #expect(MeshChecks.volume(mesh) > 0, "piece \(n) is inside out")
            let slivers = (0..<mesh.triangleCount).filter { MeshChecks.triangleArea(mesh, $0) < 1e-9 }
            #expect(slivers.isEmpty, "piece \(n): \(slivers.count) zero-area triangles")
        }
    }

    /// Any part reaching the dial's heights (pipes and arbors) passes through a hole with room
    /// to turn: no point within its outer radius plus 0.02 mm is dial material. Parts above and
    /// below (motion works, hands) must keep out of those heights.
    @Test(arguments: plateStyles)
    func everyPartAtTheDialsHeightsPassesThroughAHole(style: Dial.Style) throws {
        let plate = try #require(DialShape.plateOutline(for: style))
        let clearance = 0.02
        var crossing: [String] = []
        for part in Watch.parts where part.bottom < Dial.back && part.top > Dial.printingFront {
            crossing.append(part.name)
            let axis = GoingTrain.axis(of: part.arbor)
            let radius = TrainPartShape.outerRadius(of: part) + clearance
            let points = [axis] + Outline.circle(radius: radius, maxStep: 0.01).map { axis + $0 }
            let blocked = points.filter { Self.isMaterial($0, plate) }
            #expect(blocked.isEmpty, "\(part.name) runs into the \(style) dial")
        }
        // The pipes carrying the minute and hour hands (and the center arbor inside them), and the
        // fourth arbor for the seconds.
        #expect(Set(crossing) == ["cannon pinion pipe", "hour wheel pipe", "center arbor, dial end", "fourth arbor"],
                "parts at the dial's heights: \(crossing)")
    }

    @Test(arguments: plateStyles)
    func printingSitsOnThePlate(style: Dial.Style) throws {
        let plate = try #require(DialShape.plateOutline(for: style))
        for outline in DialShape.printingOutlines() {
            for p in outline.outer {
                #expect(Self.isMaterial(p, plate), "printing at \(p) hangs off the \(style) dial")
            }
        }
    }

    /// Seen from the dial, +X runs to the left: XII must sit towards the crown (+Y), III on the
    /// right (−X) and IX on the left (+X).
    @Test func numeralsStandAtTheirHoursSeenFromTheDial() {
        let twelve = Self.center(of: DialShape.hourNumeralOutlines("XII", at: 12))
        let three = Self.center(of: DialShape.hourNumeralOutlines("III", at: 3))
        let nine = Self.center(of: DialShape.hourNumeralOutlines("IX", at: 9))
        // Within 0.2 mm across: letters' side spacing isn't symmetric, so text centered by its
        // advance width sits a little off its middle.
        #expect(abs(twelve.x) < 0.2 && twelve.y > 13)
        #expect(three.x < -13 && abs(three.y) < 0.2)
        #expect(nine.x > 13 && abs(nine.y) < 0.2)
    }

    /// Mirror-image text is the easy mistake: "XI" at 11 o'clock must read X then I left to right
    /// seen from the dial, so the X (the wider letter) is the piece further from 12.
    @Test func numeralsReadLeftToRightFromTheDial() {
        let pieces = DialShape.hourNumeralOutlines("XI", at: 12)
        #expect(pieces.count == 2)
        // At 12 the numeral stands upright: reading left to right seen from the dial is +X to −X.
        let sorted = pieces.sorted { Self.center(of: [$0]).x > Self.center(of: [$1]).x }
        #expect(sorted[0].area > sorted[1].area, "the X should come first, on the dial's left")
    }

    // MARK: Helpers

    /// Inside the outline's outer boundary and in none of its holes.
    static func isMaterial(_ p: SIMD2<Double>, _ outline: Outline) -> Bool {
        Lettering.isInside(p, outline.outer) && !outline.holes.contains { Lettering.isInside(p, $0) }
    }

    static func center(of outlines: [Outline]) -> SIMD2<Double> {
        let points = outlines.flatMap(\.outer)
        return points.reduce(.zero, +) / Double(points.count)
    }
}

import Foundation
import Testing
import simd
@testable import Geometry
@testable import Movement

/// The plates and bridges against everything that moves: every arbor passes through a hole in
/// each plate or bridge it crosses, every wheel turns in its sink or under its relief, and each
/// arbor is held by a plate below and a bridge above.
@Suite struct FrameClearanceTests {
    /// The gap kept between a moving part and the frame, millimeters. The barrel arbor's bearing
    /// in the barrel bridge is the closest fit (0.02).
    static let gap = 0.01

    /// Each slab's region traced into outlines, by part name then slab, once for the suite:
    /// tracing (marching squares on a fine grid) is the slow part of the tests that read it.
    static let outlines: [String: [[Outline]]] = Dictionary(
        Frame.parts.map { ($0.name, $0.slabs.map { RegionContour.outlines(of: $0.region) }) },
        uniquingKeysWith: { first, _ in first })

    /// The slabs that share some height with `bottom ... top` (touching faces don't count).
    private func slabs(overlapping bottom: Double, _ top: Double) -> [(part: FramePart, slab: FramePart.Slab)] {
        Frame.parts.flatMap { part in
            part.slabs.filter { $0.bottom < top && bottom < $0.top }.map { (part, $0) }
        }
    }

    /// Whether the slab's bounding box comes within `reach` of `center`: a slab that doesn't can't
    /// touch anything inside that circle, so its exact (slow) check is skipped.
    private func isNear(_ slab: FramePart.Slab, _ center: SIMD2<Double>, reach: Double) -> Bool {
        let box = slab.region.bounds
        return center.x + reach >= box.min.x && center.x - reach <= box.max.x
            && center.y + reach >= box.min.y && center.y - reach <= box.max.y
    }

    /// Points covering a disc: a grid inside and a fine ring at its edge, plus `gap`.
    private func discPoints(_ center: SIMD2<Double>, radius: Double) -> [SIMD2<Double>] {
        let r = radius + Self.gap
        let ringSteps = max(64, Int(2 * Double.pi * r / 0.01))
        var points = (0..<ringSteps).map { k in
            let a = 2 * Double.pi * Double(k) / Double(ringSteps)
            return center + r * SIMD2(cos(a), sin(a))
        }
        let spacing = 0.04
        for x in stride(from: -r, through: r, by: spacing) {
            for y in stride(from: -r, through: r, by: spacing) where x * x + y * y <= r * r {
                points.append(center + SIMD2(x, y))
            }
        }
        return points
    }

    /// Every part that turns (the balance swings right round, so it counts) is drawn as the disc
    /// it sweeps; none reaches into a plate or bridge at its heights. The hairspring too, as the
    /// disc it fills, against everything but the stud and regulator pins that hold it.
    @Test func turningPartsClearTheFrame() {
        var swept = Watch.parts.filter { $0.arbor != .palletFork }.map {
            (name: $0.name, center: Watch.axis(of: $0.arbor), radius: TrainPartShape.outerRadius(of: $0),
             bottom: $0.bottom, top: $0.top)
        }
        let springReach = Hairspring.centerline(balanceAngle: 0).map { simd_length($0) }.max()! + Hairspring.width / 2
        swept.append((name: "hairspring", center: Balance.axis, radius: springReach,
                      bottom: Hairspring.bottom, top: Hairspring.top))
        for part in swept {
            let points = discPoints(part.center, radius: part.radius)
            // The stud and regulator pins hold the spring, so stand in its circle: checked against
            // its true shape in `RegulatorTests` instead.
            for (frame, slab) in slabs(overlapping: part.bottom, part.top)
            where (part.name != "hairspring" || !Regulator.holdingTheSpring.contains(frame.name))
                && isNear(slab, part.center, reach: part.radius + Self.gap) {
                let hit = points.first { slab.region.contains($0) }
                #expect(hit == nil, "\(part.name) reaches into the \(frame.name) (z \(slab.bottom)…\(slab.top)) at \(hit.map { "\($0)" } ?? "")")
            }
        }
    }

    /// The pallet fork rocks rather than turns: its pieces, by their true outlines, at angles from
    /// a little beyond one banking to a little beyond the other, clear the frame by 0.01 mm.
    /// (Its arbor and hub are round: their circles.)
    @Test func palletForkClearsTheFrameAcrossItsSwing() {
        let margin = 1.0 * Double.pi / 180
        let angles = stride(from: PalletFork.exitLockedAngle - margin, through: PalletFork.entryLockedAngle + margin,
                            by: 0.5 * Double.pi / 180)
        for part in Watch.parts where part.arbor == .palletFork {
            let local: [SIMD2<Double>]
            switch part.shape {
            case .outline(let corners):
                local = FlatOutlines.filled(corners, spacing: 0.02)
            case .round(let radius, _):
                local = FlatOutlines.filled(Outline.circle(radius: radius, maxStep: 0.05), spacing: 0.02)
            default:
                Issue.record("\(part.name): a fork part of an unexpected shape")
                continue
            }
            for (frame, slab) in slabs(overlapping: part.bottom, part.top) {
                for angle in angles {
                    let c = cos(angle + part.mountingAngle), s = sin(angle + part.mountingAngle)
                    let hit = local.lazy.map { PalletFork.pivot + SIMD2($0.x * c - $0.y * s, $0.x * s + $0.y * c) }
                        .first { slab.region.distance(to: $0) < Self.gap }
                    #expect(hit == nil, "\(part.name) at \(angle * 180 / .pi)° reaches into the \(frame.name) at \(hit.map { "\($0)" } ?? "")")
                }
            }
        }
    }

    /// Each arbor that turns in jewels (all but the minute wheel, on its stud, and the hour wheel,
    /// round the cannon pinion) has a plate or bridge below its parts and one above with a hole
    /// at its axis: material within 2 mm of the axis, but not at it.
    @Test func everyArborIsHeldBelowAndAbove() {
        for arbor in Arbor.allCases where arbor != .minuteWheel && arbor != .hourWheel {
            let parts = Watch.parts.filter { $0.arbor == arbor && $0.name.contains("pivot") == false }
            let low = parts.map(\.bottom).min()!, high = parts.map(\.top).max()!
            let middle = (low + high) / 2
            let axis = Watch.axis(of: arbor)
            let ring = (0..<72).map { axis + 2.0 * SIMD2(cos(Double($0) * .pi / 36), sin(Double($0) * .pi / 36)) }
            func holds(_ slab: FramePart.Slab) -> Bool {
                !slab.region.contains(axis) && ring.contains { slab.region.contains($0) }
            }
            let slabs = Frame.parts.flatMap(\.slabs)
            #expect(slabs.contains { $0.top <= middle && holds($0) }, "\(arbor): nothing holds it below")
            #expect(slabs.contains { $0.bottom >= middle && holds($0) }, "\(arbor): nothing holds it above")
        }
    }

    /// ETA's CT 6497-2: Ø 36.60 mm, 4.50 mm high. The plate is drawn at ETA's diameter. The frame
    /// as measured from the CAD model is 4.21 mm from the plate's dial side to the bridges'
    /// backs; the ratchet and click screws' heads stand 0.09 mm above them (4.29). It may come
    /// within 0.3 mm of ETA's height but never exceed it.
    @Test func frameMatchesETAsSize() {
        #expect(abs(2 * MainPlate.radius - 36.60) < 1e-9)
        let reach = Self.outlines.values.joined().joined().flatMap(\.outer).map { simd_length($0) }.max()!
        #expect(reach <= MainPlate.radius + 0.001, "something reaches past the plate: \(reach) mm")
        let (bottom, top) = Frame.heightRange
        #expect(top - bottom <= 4.50 && top - bottom >= 4.20, "\(top - bottom) mm")
    }

    /// Each slab of the plates and bridges is a closed solid, faces outwards, and follows its
    /// region: every outline point lies within 0.01 mm of the region's edge. (Stacked slabs share
    /// faces, so the part's whole mesh isn't checked as one solid.)
    @Test(arguments: Frame.parts.map(\.name))
    func framePartIsAClosedSolidThatFollowsItsShape(name: String) {
        let part = Frame.parts.first { $0.name == name }!
        for (slab, outlines) in zip(part.slabs, Self.outlines[name]!) {
            let mesh = FramePartShape.mesh(of: outlines, for: slab)
            #expect(mesh.triangleCount > 0)
            #expect(MeshChecks.edgeProblems(mesh).isEmpty, "\(name), z \(slab.bottom)…\(slab.top)")
            #expect(MeshChecks.volume(mesh) > 0, "\(name), z \(slab.bottom)…\(slab.top)")
            for outline in outlines {
                for p in outline.outer + outline.holes.flatMap({ $0 }) {
                    #expect(abs(slab.region.distance(to: p)) < 0.01, "\(name) at \(p)")
                }
            }
        }
    }
}

import Foundation
import Testing
@testable import Movement

/// What is set in or on the plates and bridges: the jewels, the balance's shock settings, the
/// winding works, the regulator and the screws.
/// ETA's 17 jewels, one on each pivot; each fitting in an empty hole; each screw head resting on
/// its bridge.
@Suite struct FrameFittingTests {
    /// The arbors that turn in jewels (the barrel turns in brass bearings; the minute wheel on a
    /// stud, the hour wheel round the cannon pinion).
    static let jeweledArbors: [Arbor] = [.center, .third, .fourth, .escape, .palletFork, .balance]

    /// The round parts of `arbor` that share some height with `bottom ... top`.
    func roundParts(of arbor: Arbor, overlapping bottom: Double, _ top: Double) -> [(radius: Double, part: TrainPart)] {
        Watch.parts.filter { $0.arbor == arbor && $0.bottom < top && bottom < $0.top }.compactMap { part in
            if case .round(let radius, _) = part.shape { (radius, part) } else { nil }
        }
    }

    /// ETA's CT 6497-2: 17 jewels. 14 in the frame, plus the impulse pin and two pallet stones.
    @Test func movementHasSeventeenJewels() {
        let rubyParts = Watch.parts.filter { $0.metal == .ruby }.map(\.name).sorted()
        #expect(rubyParts == ["entry stone", "exit stone", "impulse pin"])
        #expect(Jewels.all.count + rubyParts.count == 17)
        #expect(Jewels.parts.allSatisfy { $0.metal == .ruby })
    }

    /// Each jeweled arbor has one hole jewel below its wheels and one above, on its axis, each
    /// with the arbor passing through it and clear of its hole by 0.01 mm. The balance also has a
    /// cap jewel beyond each hole jewel, against the pivot's end.
    @Test(arguments: jeweledArbors)
    func arborTurnsInAJewelAtEachEnd(_ arbor: Arbor) {
        let parts = Watch.parts.filter { $0.arbor == arbor }
        let low = parts.map(\.bottom).min()!, high = parts.map(\.top).max()!
        // Between the jewels: the wheels, pinions, rollers and fork pieces (not the arbor itself,
        // nor a hand, which reaches out past the plate's dial side).
        let working = parts.filter { part in
            switch part.shape {
            case .round, .hand: false
            default: true
            }
        }
        let middle = (working.map(\.bottom).min()! + working.map(\.top).max()!) / 2

        let jewels = Jewels.all.filter { $0.arbor == arbor }
        let holes = jewels.filter { $0.holeRadius > 0 }
        #expect(holes.filter { $0.top < middle }.count == 1, "\(arbor): one hole jewel below")
        #expect(holes.filter { $0.bottom > middle }.count == 1, "\(arbor): one hole jewel above")
        for jewel in holes {
            let through = roundParts(of: arbor, overlapping: jewel.bottom, jewel.top)
            #expect(!through.isEmpty, "\(jewel.name): the arbor doesn't reach it")
            for (radius, part) in through {
                #expect(radius + 0.01 <= jewel.holeRadius, "\(part.name) is too thick for the \(jewel.name)")
            }
        }

        let caps = jewels.filter { $0.holeRadius == 0 }
        #expect(caps.count == (arbor == .balance ? 2 : 0))
        for cap in caps {
            let above = cap.bottom > middle
            // Beyond the pivot's end, and just beyond the hole jewel on the same side.
            #expect(above ? cap.bottom >= high : cap.top <= low, "\(cap.name) cuts the pivot")
            let hole = holes.first { ($0.bottom > middle) == above }
            let gap = hole.map { above ? cap.bottom - $0.top : $0.bottom - cap.top }
            #expect(gap.map { $0 >= 0 && $0 <= 0.1 } ?? false, "\(cap.name) is \(gap.map { "\($0)" } ?? "?") mm from its hole jewel")
        }
    }

    /// No plate, bridge or other fitting reaches into a jewel, a shock setting, a winding-works or
    /// regulator part or a screw head: each sits in a hole, sink or recess of its own. Checked on
    /// a 0.02 mm grid over each fitting, 0.005 mm inside its edge (a jewel fills its hole exactly).
    /// A part whose bounding box misses the fitting's can't reach into it, so it is skipped, and a
    /// point outside a part's box is skipped before the slower exact test: same result, faster.
    @Test func fittingsSitInEmptyHoles() {
        let slabs = Frame.parts.flatMap { part in part.slabs.map { (part.name, $0, $0.region.bounds) } }
        for fitting in Frame.fittings {
            for slab in fitting.slabs {
                let (lo, hi) = slab.region.bounds
                var points: [SIMD2<Double>] = []
                for x in stride(from: lo.x, through: hi.x, by: 0.02) {
                    for y in stride(from: lo.y, through: hi.y, by: 0.02) where slab.region.distance(to: [x, y]) < -0.005 {
                        points.append([x, y])
                    }
                }
                #expect(!points.isEmpty, "\(fitting.name): no points")
                for (name, plate, box) in slabs where name != fitting.name
                    && plate.bottom < slab.top && slab.bottom < plate.top
                    && all(box.min .< hi) && all(lo .< box.max) {
                    let hit = points.first {
                        all(box.min .< $0) && all($0 .< box.max) && plate.region.contains($0)
                    }
                    #expect(hit == nil, "the \(name) reaches into the \(fitting.name) at \(hit.map { "\($0)" } ?? "")")
                }
            }
        }
    }

    /// Each screw head sits on the floor of its sink: its bridge (or wheel, or click) has
    /// material right under it.
    @Test func screwHeadsRestOnTheirBridges() {
        for screw in Screws.all {
            let bridge = Frame.parts.first { $0.name == screw.bridge }
            #expect(bridge != nil, "\(screw.name): no part named \(screw.bridge)")
            let under = bridge?.slabs.first { abs($0.top - screw.bottom) < 1e-9 }
            #expect(under != nil, "\(screw.name): no face of the \(screw.bridge) at \(screw.bottom)")
            let ring = (0..<36).map { k in
                screw.center + 0.7 * screw.headRadius * SIMD2(cos(Double(k) * .pi / 18), sin(Double(k) * .pi / 18))
            }
            #expect(under.map { slab in ring.allSatisfy { slab.region.contains($0) } } ?? false,
                    "\(screw.name): nothing under its head")
        }
    }
}

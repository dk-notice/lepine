import Foundation
import Testing
import simd
@testable import Movement

/// The winding works standing still: the crown wheel's teeth in the ratchet's gaps, the click's
/// finger in one too, nothing cutting into anything.
@Suite struct WindingWorksTests {
    /// Points every 0.004 mm over the square of `half` round `center` that lie inside `region`:
    /// fine enough that two parts meant to be 0.01 mm apart can't overlap between them unseen.
    func points(of region: FlatRegion, round center: SIMD2<Double>, half: Double) -> [SIMD2<Double>] {
        var out: [SIMD2<Double>] = []
        for x in stride(from: center.x - half, through: center.x + half, by: 0.004) {
            for y in stride(from: center.y - half, through: center.y + half, by: 0.004) where region.contains([x, y]) {
                out.append([x, y])
            }
        }
        return out
    }

    func region(_ part: FramePart, at z: Double) -> FlatRegion {
        part.slabs.first { $0.bottom < z && z < $0.top }!.region
    }

    /// Where the wheels meet, a crown-wheel tooth reaches into a ratchet gap: their tip circles
    /// overlap by over 0.4 mm (the teeth are about 0.7 mm high), crown-wheel material lies 0.3 mm
    /// inside the ratchet's tip circle, and no crown-wheel point comes within 0.01 mm of a ratchet
    /// tooth.
    @Test func crownAndRatchetWheelsInterlock() {
        let w = WindingWorks.self
        let apart = simd_distance(w.ratchetCenter, w.crownWheelCenter)
        #expect(w.ratchetTeeth.tip + w.crownWheelTeeth.tip - apart > 0.4, "tip circles overlap too little")
        let z = (max(w.ratchetBottom, w.crownWheelBottom) + min(w.ratchetTop, w.crownWheelTop)) / 2
        let ratchet = region(w.ratchetWheel, at: z), crown = region(w.crownWheel, at: z)
        let meet = w.ratchetCenter + (w.crownWheelCenter - w.ratchetCenter) * (w.ratchetTeeth.root + 0.35) / apart
        let crownNear = points(of: crown, round: meet, half: 0.9)
        #expect(crownNear.contains { simd_distance($0, w.ratchetCenter) < w.ratchetTeeth.tip - 0.3 },
                "no crown-wheel tooth reaches into the ratchet's teeth")
        let closest = crownNear.map { ratchet.distance(to: $0) }.min()!
        #expect(closest > 0.01, "crown wheel within \(closest) mm of the ratchet")
    }

    /// The click's finger reaches past the ratchet's tips to within 0.2 mm of its root, and keeps
    /// 0.01 mm from the teeth either side.
    @Test func clickRestsInARatchetGap() {
        let w = WindingWorks.self
        let z = (max(w.ratchetBottom, w.clickBottom) + min(w.ratchetTop, w.clickTop)) / 2
        let ratchet = region(w.ratchetWheel, at: z), click = region(w.click, at: z)
        let gap = WindingWorks.polar(w.ratchetCenter, w.ratchetTeeth.tip, w.clickGapAngle)
        let clickNear = points(of: click, round: gap, half: 0.6)
        let deepest = clickNear.map { simd_distance($0, w.ratchetCenter) }.min()!
        #expect(deepest < w.ratchetTeeth.root + 0.2, "the click's finger reaches only \(deepest) mm from the ratchet's axis")
        let closest = clickNear.map { ratchet.distance(to: $0) }.min()!
        #expect(closest > 0.01, "click within \(closest) mm of the ratchet")
    }

    /// The ratchet and crown wheel are each held by a screw on their axis.
    @Test func eachWheelHasItsScrewOnItsAxis() {
        for (wheel, center) in [("ratchet wheel", WindingWorks.ratchetCenter), ("crown wheel", WindingWorks.crownWheelCenter)] {
            let screws = Screws.all.filter { $0.bridge == wheel }
            #expect(screws.count == 1, "\(wheel): \(screws.count) screws")
            #expect(screws.allSatisfy { simd_distance($0.center, center) < 1e-9 }, "\(wheel): screw off its axis")
        }
    }
}

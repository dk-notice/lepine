import Testing
@testable import Geometry
import Movement

/// Tracing a flat region into outlines (`RegionContour`).
struct RegionContourTests {
    /// A ring with a tab: one outer boundary and one hole, neither a plain circle.
    static let region = FlatRegion.subtracting(
        .union([.circle(center: SIMD2(0, 0), radius: 2),
                .polygon([SIMD2(1.5, -0.5), SIMD2(3, -0.5), SIMD2(3, 0.5), SIMD2(1.5, 0.5)])]),
        .circle(center: SIMD2(0.2, 0.1), radius: 0.8))

    /// Each loop starts at its lowest point (within a grid step), not wherever a dictionary
    /// happens to list first. Swift seeds its hashing afresh in each process, so a start taken
    /// from a dictionary's order changes from run to run; thinning keeps the start and works out
    /// from it, so the outlines, and the rendered pixels at their edges, changed with it.
    @Test func eachLoopStartsAtItsLowestPoint() {
        let outlines = RegionContour.outlines(of: Self.region)
        #expect(outlines.count == 1)
        #expect(outlines.first?.holes.count == 1)
        for loop in outlines.flatMap({ [$0.outer] + $0.holes }) {
            let lowest = loop.map(\.y).min()!
            #expect(loop[0].y <= lowest + RegionContour.step)
        }
    }
}

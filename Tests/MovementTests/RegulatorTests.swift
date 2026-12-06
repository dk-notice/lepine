import Foundation
import Testing
import simd
@testable import Movement

/// The hairspring against what holds it, by its true shape at every swing it is drawn at: the
/// regulator pins stand either side of the strip without touching it, and its end is in the stud.
@Suite struct RegulatorTests {
    /// The strip's middle line in the plate's frame, at each of the shapes drawn.
    var centerlines: [[SIMD2<Double>]] {
        Hairspring.shapeAngles.map { angle in Hairspring.centerline(balanceAngle: angle).map { Balance.axis + $0 } }
    }

    func distance(_ p: SIMD2<Double>, toSegment a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        let t = max(0, min(1, simd_dot(p - a, b - a) / simd_length_squared(b - a)))
        return simd_distance(p, a + t * (b - a))
    }

    /// Each pin's edge keeps 0.005 mm from the strip's faces; one pin is inside the strip's arc
    /// and the other outside, and the line between them crosses the strip.
    @Test func pinsStandEitherSideOfTheSpring() {
        let pins = Regulator.pinCenters
        #expect(pins.count == 2)
        let radii = pins.map { simd_distance($0, Balance.axis) }
        #expect(radii.min()! < Hairspring.studRadius && radii.max()! > Hairspring.studRadius, "pins on one side: \(radii)")
        for line in centerlines {
            let segments = Array(zip(line, line.dropFirst()))
            for pin in pins {
                let nearest = segments.map { distance(pin, toSegment: $0.0, $0.1) }.min()!
                let clearance = nearest - Hairspring.width / 2 - Regulator.pinRadius
                #expect(clearance > 0.005, "a pin \(clearance) mm from the spring")
            }
            // The strip crosses the segment between the pins: its points change side of that line.
            let across = segments.contains { a, b in
                func side(_ p: SIMD2<Double>) -> Double {
                    let d = pins[1] - pins[0], q = p - pins[0]
                    return d.x * q.y - d.y * q.x
                }
                let crosses = (side(a) < 0) != (side(b) < 0)
                let between = distance(pins[0], toSegment: a, b) + distance(pins[1], toSegment: a, b)
                    <= simd_distance(pins[0], pins[1]) + 1e-6
                return crosses && between
            }
            #expect(across, "the spring doesn't pass between the pins")
        }
    }

    /// The strip's end, and its last 0.1 mm, are inside the stud's post at the spring's heights,
    /// in every shape (the outer arc doesn't move); the rest of the strip clears the post by 0.005 mm.
    @Test func studHoldsTheSpringsEnd() {
        let post = Regulator.stud.slabs.first { $0.bottom <= Hairspring.bottom && Hairspring.top <= $0.top }
        #expect(post != nil, "no part of the stud spans the spring's heights")
        for line in centerlines {
            let end = line.last!, before = line[line.count - 2]
            let back = end + (before - end) / simd_distance(before, end) * 0.1
            #expect(post.map { $0.region.contains(end) && $0.region.contains(back) } ?? false, "the spring's end isn't in the stud")
            // Away from the end (beyond the post's radius and half the strip), the strip is outside it.
            let reach = 0.2 + Hairspring.width / 2 + 0.005
            for p in line where simd_distance(p, end) > reach + 0.05 {
                let clear = (post?.region.distance(to: p) ?? 0) - Hairspring.width / 2
                #expect(clear > 0.005, "the spring passes \(clear) mm from the stud at \(p)")
            }
        }
    }
}

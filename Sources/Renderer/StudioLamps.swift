import Foundation

/// The studio's lamps: its pixels far brighter than the rest, split off so the ray tracing can
/// aim shadow rays at them (step 13a). Ray-traced shadows used to come from rays drawn round a
/// surface's reflection, which rarely meet a lamp, so blocked lamplight couldn't be told from
/// blocked wall; aimed rays find where each lamp is covered, and the shadows fall away from it.
///
/// Each pixel brighter than `threshold` times the studio's mean luminance gives the lamps its
/// light above that level: `lamp = light × (1 − limit / luminance)`, so what stays (the rest of
/// the studio) is capped at `limit` and continuous at the lamps' edges. In "Studio Small 09"
/// (the 2k image, measured 2026-12-07), pixels over 50 times the mean are two small lamps low on
/// the horizon, 1,232 pixels, up to 634 times the mean; their light above the limit is 8.9% of
/// the studio's (`LampShadowTests`).
struct StudioLamps {
    /// Pixels brighter than this many times the studio's mean luminance give light to the lamps.
    /// 50 keeps the two small lamps only. At 10 (48.6% of the light, the large softbox too) or
    /// 20 the window's grain after 32 frames was about twice today's in the test scenes (6–12
    /// levels from a clean still against 3–5); at 50, 3.3–6.3 (step 13a).
    static let threshold: Float = 50

    let width: Int
    let height: Int
    /// The lamps alone, RGBA floats, laid out as the studio image.
    let pixels: [Float]
    /// The lamp pixels' indices (row × width + column) and the running sum of their power
    /// (luminance × solid angle), normalized to end at 1: a uniform number picks a pixel in
    /// proportion to its power by a binary search.
    let texels: [UInt32]
    let cumulative: [Float]
    /// The lamps' total power: luminance times solid angle, summed. The density of a direction
    /// picked this way is that direction's lamp luminance over `power`.
    let power: Float

    init(_ image: StudioImage) {
        let width = image.width, height = image.height
        let p = image.pixels
        func luminance(_ i: Int) -> Float { 0.2126 * p[i * 4] + 0.7152 * p[i * 4 + 1] + 0.0722 * p[i * 4 + 2] }
        func solidAngle(row: Int) -> Float {
            let theta = (Float(row) + 0.5) / Float(height) * .pi
            return (2 * .pi / Float(width)) * (.pi / Float(height)) * sin(theta)
        }
        var light = 0.0, sphere = 0.0
        for row in 0..<height {
            let omega = Double(solidAngle(row: row))
            for column in 0..<width {
                light += Double(luminance(row * width + column)) * omega
                sphere += omega
            }
        }
        let limit = Self.threshold * Float(light / sphere)

        var lamps = [Float](repeating: 0, count: p.count)
        var texels: [UInt32] = []
        var sums: [Double] = []
        var total = 0.0
        for row in 0..<height {
            let omega = Double(solidAngle(row: row))
            for column in 0..<width {
                let i = row * width + column
                let y = luminance(i)
                guard y > limit else { continue }
                let share = 1 - limit / y
                for c in 0..<3 { lamps[i * 4 + c] = p[i * 4 + c] * share }
                lamps[i * 4 + 3] = 1
                total += Double(y * share) * omega
                texels.append(UInt32(i))
                sums.append(total)
            }
        }
        self.width = width
        self.height = height
        pixels = lamps
        self.texels = texels
        cumulative = sums.map { Float($0 / max(total, 1e-30)) }
        power = Float(total)
    }
}

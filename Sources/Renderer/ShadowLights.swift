import Foundation
import simd

/// The studio's lights that cast shadows in the picture without ray tracing (step 13b-1): its two
/// small bright lamps and its large softbox, split off so shadow maps can block them
/// (`ShadowMaps`). The ray tracing splits off only the two lamps (`StudioLamps`): it finds the
/// softbox's shadows with its other rays, which the picture without ray tracing doesn't have.
///
/// Each pixel brighter than `threshold` times the studio's mean luminance gives all its light to
/// the light it belongs to. `StudioLamps` gives the lamps only the light above the limit, so the
/// rest stays smooth for the ray tracing's random rays; here that would leave each light's first
/// ten times the mean unshadowed, still nearly white in a polished part's reflection, and shadow
/// maps have no noise to fear from a sharp edge. The lights are the three most powerful connected patches of such pixels; a bright pixel
/// outside them joins the nearest one within half again that patch's own reach (the softbox is
/// broken into panels), and any other stays with the rest. In "Studio Small 09" (measured
/// 2026-12-07) they are the softbox (half-widths about 13° × 11°, 25° up) and the two lamps
/// (about 2.7° × 1.2°, 13° up), 118° apart round the horizon (`ShadowLightTests`).
struct ShadowLights {
    /// 10 times the mean: the softbox's panels pass as well as the lamps (at 50, only the lamps).
    static let threshold: Float = 10
    /// How many lights cast shadows. The shaders' arrays have this length (`CastShadows.h`).
    static let count = 3

    struct Light {
        /// This light alone, RGBA floats, laid out as the studio image.
        var pixels: [Float]
        /// Towards the light's center (weighted by power), in the studio's own frame.
        var direction: SIMD3<Float>
        /// The light's long and short axes across the sky (unit vectors at right angles to
        /// `direction`, in the studio's frame), and its half-width along each as a tangent: the
        /// half-widths of a uniform ellipse with the same spread (twice its standard deviation).
        var axes: (long: SIMD3<Float>, short: SIMD3<Float>)
        var halfWidths: SIMD2<Float>
        /// Luminance times solid angle, summed.
        var power: Float
        /// Its share of `StudioEnvironment.irradiance`'s nine terms.
        var irradiance: [SIMD4<Float>]
    }

    /// Most powerful first.
    let lights: [Light]

    init(_ image: StudioImage) {
        let width = image.width, height = image.height
        let p = image.pixels
        func luminance(_ i: Int) -> Float { 0.2126 * p[i * 4] + 0.7152 * p[i * 4 + 1] + 0.0722 * p[i * 4 + 2] }
        func solidAngle(row: Int) -> Float {
            let theta = (Float(row) + 0.5) / Float(height) * .pi
            return (2 * .pi / Float(width)) * (.pi / Float(height)) * sin(theta)
        }
        func direction(_ i: Int) -> SIMD3<Float> {
            let row = i / width, column = i % width
            let theta = (Float(row) + 0.5) / Float(height) * .pi
            let phi = ((Float(column) + 0.5) / Float(width) - 0.5) * 2 * .pi
            return SIMD3(sin(theta) * sin(phi), cos(theta), -sin(theta) * cos(phi))  // directionFromEquirect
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
        func power(_ i: Int) -> Float { luminance(i) * solidAngle(row: i / width) }

        // Connected patches of bright pixels (four neighbors, wrapping round the horizon).
        var patch = [Int32](repeating: -1, count: width * height)
        var patches: [[Int]] = []
        for start in 0..<(width * height) where patch[start] < 0 && luminance(start) > limit {
            let id = Int32(patches.count)
            var members: [Int] = [], stack = [start]
            patch[start] = id
            while let i = stack.popLast() {
                members.append(i)
                let row = i / width, column = i % width
                for (r, c) in [(row - 1, column), (row + 1, column), (row, (column + 1) % width),
                               (row, (column + width - 1) % width)] where r >= 0 && r < height {
                    let j = r * width + c
                    if patch[j] < 0 && luminance(j) > limit {
                        patch[j] = id
                        stack.append(j)
                    }
                }
            }
            patches.append(members)
        }
        let strongest = patches.map { $0.reduce(0) { $0 + power($1) } }
            .enumerated().sorted { $0.element > $1.element }.prefix(Self.count).map(\.offset)
        // Each light's center and reach: the widest angle from its center to one of its pixels.
        let seeds = strongest.map { id -> (center: SIMD3<Float>, cosReach: Float) in
            let center = normalize(patches[id].reduce(SIMD3<Float>.zero) { $0 + direction($1) * power($1) })
            let widest = patches[id].map { acos(min(dot(center, direction($0)), 1)) }.max() ?? 0
            return (center, cos(1.5 * widest))
        }
        var members = [[Int]](repeating: [], count: seeds.count)
        for (id, pixels) in patches.enumerated() {
            if let own = strongest.firstIndex(of: id) {
                members[own] += pixels
                continue
            }
            for i in pixels {
                let d = direction(i)
                let nearest = seeds.indices.max { dot(seeds[$0].center, d) < dot(seeds[$1].center, d) }!
                if dot(seeds[nearest].center, d) >= seeds[nearest].cosReach { members[nearest].append(i) }
            }
        }
        lights = members.map { Self.light(of: $0, image: image, direction: direction,
                                          solidAngle: { solidAngle(row: $0 / width) }) }
            .sorted { $0.power > $1.power }
    }

    /// One light from its pixels: their light, its center, axes and spread.
    private static func light(of members: [Int], image: StudioImage,
                              direction: (Int) -> SIMD3<Float>, solidAngle: (Int) -> Float) -> Light {
        let p = image.pixels
        var pixels = [Float](repeating: 0, count: p.count)
        var samples: [(direction: SIMD3<Float>, light: SIMD3<Float>, power: Float)] = []
        for i in members {
            let y = 0.2126 * p[i * 4] + 0.7152 * p[i * 4 + 1] + 0.0722 * p[i * 4 + 2]
            let rgb = SIMD3(p[i * 4], p[i * 4 + 1], p[i * 4 + 2])
            pixels[i * 4] = rgb.x
            pixels[i * 4 + 1] = rgb.y
            pixels[i * 4 + 2] = rgb.z
            pixels[i * 4 + 3] = 1
            let omega = solidAngle(i)
            samples.append((direction(i), rgb * omega, y * omega))
        }
        let power = samples.reduce(0) { $0 + $1.power }
        let center = normalize(samples.reduce(SIMD3<Float>.zero) { $0 + $1.direction * $1.power })
        // The spread across the sky, in the plane at right angles to the center: a 2 × 2
        // covariance in any two axes there, then its principal axes.
        let helper: SIMD3<Float> = abs(center.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]
        let a = normalize(cross(helper, center)), b = cross(center, a)
        var saa: Float = 0, sab: Float = 0, sbb: Float = 0
        for s in samples {
            let t = s.direction / max(dot(s.direction, center), 1e-3)  // onto the tangent plane
            let x = dot(t, a), y = dot(t, b)
            saa += s.power * x * x
            sab += s.power * x * y
            sbb += s.power * y * y
        }
        saa /= power; sab /= power; sbb /= power
        let angle = 0.5 * atan2(2 * sab, saa - sbb)
        let long = cos(angle) * a + sin(angle) * b, short = cross(center, long)
        let mean = (saa + sbb) / 2, offset = sqrt(max(((saa - sbb) / 2) * ((saa - sbb) / 2) + sab * sab, 0))
        let halfWidths = 2 * SIMD2(sqrt(mean + offset), sqrt(max(mean - offset, 0)))
        return Light(pixels: pixels, direction: center, axes: (long, short), halfWidths: halfWidths,
                     power: power,
                     irradiance: StudioEnvironment.irradianceTerms(of: samples.map { ($0.direction, $0.light) }))
    }
}

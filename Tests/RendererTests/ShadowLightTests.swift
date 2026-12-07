import Foundation
import Testing
import simd
@testable import Renderer

/// The lights that cast shadows without ray tracing (step 13b-1, `ShadowLights`): the studio's
/// softbox and its two lamps, split off from the rest of its light.
@Suite struct ShadowLightTests {
    /// The softbox is the most powerful and widest, high up; the lamps narrow and low, about
    /// 120° apart round the horizon (measured: softbox 13° × 11° half-widths at 25° up, lamps
    /// about 2.7° × 1.2° at 13° up, 118° apart, step 13b-1).
    @Test func theSoftboxAndTwoLampsAreSplitOff() throws {
        let lights = try StudioEnvironment.shadowLights.get().lights
        #expect(lights.count == ShadowLights.count)
        let degrees = { (tangent: Float) in atan(tangent) * 180 / .pi }
        let softbox = lights[0], lamps = lights[1...]
        #expect(degrees(softbox.halfWidths.x) > 8 && degrees(softbox.halfWidths.x) < 20)
        #expect(asin(softbox.direction.y) * 180 / .pi > 15)
        for lamp in lamps {
            #expect(degrees(lamp.halfWidths.x) < 5)
            #expect(abs(asin(lamp.direction.y) * 180 / .pi - 13) < 5)
        }
        let apart = acos(dot(lights[1].direction, lights[2].direction)) * 180 / .pi
        #expect(abs(apart - 118) < 10)
    }

    /// Each light holds its pixels' whole light, all over the threshold, so the rest of the
    /// studio plus the lights is the studio: their diffuse terms add up to less than the whole's,
    /// and the softbox gives over half the light of a surface facing it.
    @Test func theLightsArePartOfTheStudio() throws {
        let image = try StudioEnvironment.studioImage.get()
        let lights = try StudioEnvironment.shadowLights.get().lights
        var light = 0.0, sphere = 0.0
        for row in 0..<image.height {
            let theta = (Double(row) + 0.5) / Double(image.height) * .pi
            let omega = (2 * .pi / Double(image.width)) * (.pi / Double(image.height)) * sin(theta)
            for column in 0..<image.width {
                let i = (row * image.width + column) * 4
                light += Double(0.2126 * image.pixels[i] + 0.7152 * image.pixels[i + 1] + 0.0722 * image.pixels[i + 2]) * omega
                sphere += omega
            }
        }
        let limit = Float(Double(ShadowLights.threshold) * light / sphere)
        for l in lights {
            for i in stride(from: 0, to: l.pixels.count, by: 4) where l.pixels[i + 3] > 0 {
                #expect(0.2126 * l.pixels[i] + 0.7152 * l.pixels[i + 1] + 0.0722 * l.pixels[i + 2] > limit)
                #expect(l.pixels[i] == image.pixels[i] && l.pixels[i + 1] == image.pixels[i + 1])
            }
        }
        let share = Double(lights.reduce(0) { $0 + $1.power }) / light
        #expect(share > 0.2 && share < 0.6, "the lights: \(share * 100)% of the studio's light")

        // The diffuse light of a surface facing the softbox: the whole studio's and the softbox's.
        let whole = try StudioEnvironment.studioImage.get()
        let terms = StudioEnvironment.irradianceTerms(whole.pixels, width: whole.width, height: whole.height)
        let n = lights[0].direction
        func value(_ t: [SIMD4<Float>]) -> Float {
            let v = t[0] + t[1] * n.y + t[2] * n.z + t[3] * n.x + t[4] * (n.x * n.y) + t[5] * (n.y * n.z)
                + t[6] * (3 * n.z * n.z - 1) + t[7] * (n.x * n.z) + t[8] * (n.x * n.x - n.y * n.y)
            return v.y
        }
        let softboxShare = value(lights[0].irradiance) / value(terms)
        let sum = lights.reduce(Float(0)) { $0 + value($1.irradiance) }
        #expect(softboxShare > 0.5 && sum < value(terms), "softbox: \(softboxShare * 100)%")
    }
}

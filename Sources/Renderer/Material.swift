import Foundation
import simd

/// How a surface reflects light, in the parameters of Filament's standard material model
/// (google.github.io/filament/Filament.md.html, "Parameterization"): a base color, how metallic it
/// is, how rough, and, for non-metals, how much light the clear surface itself reflects.
public struct Material: Sendable, Equatable {
    /// Linear RGB, 0...1. A metal's reflection color; a non-metal's diffuse color.
    public var baseColor: SIMD3<Float>
    /// 1 for a metal, 0 for anything else (enamel, ruby).
    public var metallic: Float
    /// Perceptual roughness, 0 (mirror) ... 1 (fully matte); squared before use, as in Filament.
    public var roughness: Float
    /// Non-metals only: reflectance at normal incidence is 0.16 · reflectance² (Filament), so
    /// 0.5 gives the 4% of glass and most plastics and enamels.
    public var reflectance: Float
    /// The pattern of machining grooves on the part's flat faces (step 7c-1); plain by default.
    public var finish: Finish = .plain
    /// 0 ... 1: how much rougher the finish's surface is across its grooves than along them, so
    /// how far its reflections stretch across them (Filament's anisotropy). Unused when plain.
    public var anisotropy: Float = 0
    /// Nanometers of oxide film over the surface, as on blued steel (step 7c-2); 0 for none. The
    /// film's interference replaces the plain reflection color (`MeshShading.h`, "Blued steel").
    public var filmThickness: Float = 0
    /// Linear RGB, per millimeter (natural log): how fast light is absorbed inside a clear
    /// material, as ruby (step 7c-3). Nonzero makes the material clear to the ray tracing, which
    /// follows light through it (Beer–Lambert: e^(−absorption · mm) of it gets through) and gives
    /// it no diffuse light. The studio-lit picture still draws it opaque, from `baseColor`.
    public var absorption: SIMD3<Float> = .zero
    /// Clear materials only: the share of the green and blue light absorbed inside that comes
    /// back out as red, as ruby's chromium fluoresces at 694 nm (step 7c-3). Ray tracing only.
    public var fluorescence: Float = 0

    /// Whether light passes into the material: the one rule for "clear" (step 12-1). The shaders'
    /// `isClear` (`MeshShading.h`) is the same rule, so they agree for any material that passes
    /// `problems` (no negative absorption); the ray tracing's G-buffer records its result as the
    /// sign of the diffuse slot's w (`RayTracing.metal`).
    public var isClear: Bool { absorption != .zero }

    public init(baseColor: SIMD3<Float>, metallic: Float, roughness: Float, reflectance: Float = 0.5) {
        self.baseColor = baseColor
        self.metallic = metallic
        self.roughness = roughness
        self.reflectance = reflectance
    }

    /// A machined finish: a pattern of fine grooves on a part's flat faces (the faces lying in its
    /// own x, y plane), worked out in the shader from the position on the part (`MeshShading.h`).
    public enum Finish: Sendable, Equatable {
        case plain
        /// Parallel stripes of arc-shaped grooves; laid out in the part's frame, so parts drawn
        /// in one frame (the bridges, in the main plate's) share unbroken stripes.
        case cotesDeGeneve
        /// Overlapping spots of circular grooves, in rows.
        case perlage
        /// Circles round a center in the part's frame (millimeters): a wheel's own axis.
        case circularGraining(center: SIMD2<Float>)

        /// The code `MeshShading.h`'s `Finish` gives it.
        var gpuCode: UInt32 {
            switch self {
            case .plain: 0
            case .cotesDeGeneve: 1
            case .perlage: 2
            case .circularGraining: 3
            }
        }

        var center: SIMD2<Float> {
            if case .circularGraining(let center) = self { center } else { .zero }
        }
    }

    /// This material with a machined finish of the given anisotropy.
    public func finished(_ finish: Finish, anisotropy: Float) -> Material {
        var m = self
        m.finish = finish
        m.anisotropy = anisotropy
        return m
    }

    /// This material made clear, light inside it absorbed at `absorption` per millimeter and
    /// `fluorescence` of the absorbed green and blue given back as red.
    public func clear(absorption: SIMD3<Float>, fluorescence: Float = 0) -> Material {
        var m = self
        m.absorption = absorption
        m.fluorescence = fluorescence
        return m
    }

    /// What's impossible about this material, empty if nothing. The shaders take every value as
    /// given, so a negative absorption (light growing inside a ruby) or a roughness past 1 would
    /// draw something odd without any error; `FrameRenderer.renderFrame` refuses such a scene.
    public var problems: [String] {
        var found: [String] = []
        func unit(_ value: Float, _ name: String) {
            if !(0...1).contains(value) { found.append("\(name) \(value) is outside 0...1") }
        }
        for i in 0..<3 { unit(baseColor[i], "baseColor[\(i)]") }
        unit(metallic, "metallic")
        unit(roughness, "roughness")
        unit(reflectance, "reflectance")
        unit(anisotropy, "anisotropy")
        unit(fluorescence, "fluorescence")
        if !(filmThickness >= 0 && filmThickness.isFinite) {
            found.append("filmThickness \(filmThickness) is not 0 or more")
        }
        // Lane by lane: a SIMD reduction such as min() may pass over a NaN.
        if !(0..<3).allSatisfy({ absorption[$0] >= 0 && absorption[$0].isFinite }) {
            found.append("absorption \(absorption) is not 0 or more")
        }
        if fluorescence > 0 && !isClear {
            found.append("fluorescence without absorption: only clear materials fluoresce")
        }
        return found
    }

    /// Blued steel: polished steel under an oxide film `filmThickness` nm thick. The shader takes
    /// the steel under a film as `steel` always (`steelUnderFilm` in `MeshShading.h`).
    public static func bluedSteel(roughness: Float, filmThickness: Float = bluingFilmThickness) -> Material {
        var m = metal(steel, roughness: roughness)
        m.filmThickness = filmThickness
        return m
    }

    /// The oxide film of deep-blue blued steel, chosen by eye. Constable measured first-order blue
    /// on iron at 72 nm (Proc. R. Soc. A 117, 1928), but the model (a clear film, no absorption)
    /// gives teal there, (0, 114, 175) in sRGB face on; 60 nm gives the deep blue of photographed
    /// screws, (0, 63, 132), 55 nm a slate purple. Tabulated in `docs/features/blued-steel.md`.
    public static let bluingFilmThickness: Float = 60

    public static func metal(_ color: SIMD3<Float>, roughness: Float) -> Material {
        Material(baseColor: color, metallic: 1, roughness: roughness)
    }

    public static func dielectric(_ color: SIMD3<Float>, roughness: Float, reflectance: Float = 0.5) -> Material {
        Material(baseColor: color, metallic: 0, roughness: roughness, reflectance: reflectance)
    }

    // Measured reflection colors of metals, linear RGB.

    /// Gold (gilding): Filament's table of metal base colors, sRGB (1.00, 0.85, 0.57).
    public static let gold = linear(fromSRGB: [1.00, 0.85, 0.57])
    /// Steel, as iron: Filament's table, sRGB (0.77, 0.78, 0.78).
    public static let steel = linear(fromSRGB: [0.77, 0.78, 0.78])
    /// Rhodium plating: electroplated rhodium reflects about 77% at 579 nm, more towards the red
    /// (Coblentz and Stair, J. Res. NBS 22, p. 93:
    /// nvlpubs.nist.gov/nistpubs/jres/22/jresv22n1p93_a1b.pdf). Not in Filament's table; the
    /// slope across red, green and blue is our estimate from that rise.
    public static let rhodium: SIMD3<Float> = [0.79, 0.77, 0.74]

    /// Ruby's refractive index, 1.76 (corundum), as a reflectance: 0.16 · r² = ((n−1)/(n+1))².
    public static let rubyReflectance = Float(sqrt(pow((1.76 - 1) / (1.76 + 1), 2) / 0.16))

    /// Ruby's absorption per millimeter, linear RGB, matched by eye to photographs of Panerai
    /// movements' jewels, a raspberry pink (owner, 2026-12-06). The starting point was the color
    /// of flame-fusion ruby (about 1% Cr₂O₃) seen through 1 and 2 mm (Yuan, Guo and Liu, "The
    /// influence of light path length on the color of synthetic ruby", Sci. Rep. 12, 5943, 2022,
    /// Table 1), which fits (0.08, 0.70, 0.38): through jewels a few tenths of a millimeter thick
    /// that is a pale grey-pink. Kept from it: green absorbed most (the 550 nm band), red least,
    /// blue between (the 465–480 nm window); deeper, with more blue let through.
    public static let rubyAbsorption: SIMD3<Float> = [0.5, 9.8, 0.6]

    /// The share of absorbed green and blue that ruby gives back as red, matched by eye with
    /// `rubyAbsorption`. Physically ruby's chromium re-emits most absorbed light at 694 nm
    /// (a quantum efficiency near 0.7, less the energy lost from green to red), but much of it
    /// stays trapped inside; the glow here is an estimate (`fluorescentGlow`, RayTracing.metal).
    public static let rubyFluorescence: Float = 0.3

    /// The standard sRGB decoding curve (IEC 61966-2-1), for colors given in sRGB.
    public static func linear(fromSRGB c: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(c.indices.map { i -> Float in
            c[i] <= 0.04045 ? c[i] / 12.92 : pow((c[i] + 0.055) / 1.055, 2.4)
        })
    }
}

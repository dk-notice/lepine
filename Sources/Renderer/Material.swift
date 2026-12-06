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

    /// The standard sRGB decoding curve (IEC 61966-2-1), for colors given in sRGB.
    public static func linear(fromSRGB c: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(c.indices.map { i -> Float in
            c[i] <= 0.04045 ? c[i] / 12.92 : pow((c[i] + 0.055) / 1.055, 2.4)
        })
    }
}

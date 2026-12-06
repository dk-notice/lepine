import Testing
@testable import Renderer

/// `Material.problems`: materials of the kinds the app uses pass, and each impossible value is
/// caught. No GPU needed. That the renderer refuses a scene with one: `OffscreenImageTests`; the
/// app's own materials are drawn, so checked, by `ReferenceImageTests`.
@Suite struct MaterialCheckTests {
    @Test func typicalMaterialsHaveNoProblems() {
        let materials: [Material] = [
            .metal(Material.gold, roughness: 0.3).finished(.circularGraining(center: [0.5, -0.3]), anisotropy: 0.6),
            .metal(Material.rhodium, roughness: 0.28).finished(.cotesDeGeneve, anisotropy: 0.7),
            .bluedSteel(roughness: 0.15),
            .dielectric([0.8, 0.8, 0.8], roughness: 1),
            .dielectric([0.6, 0.05, 0.1], roughness: 0.1, reflectance: Material.rubyReflectance)
                .clear(absorption: Material.rubyAbsorption, fluorescence: Material.rubyFluorescence),
        ]
        for m in materials { #expect(m.problems.isEmpty, "\(m.problems)") }
    }

    @Test func eachImpossibleValueIsCaught() {
        let plain = Material.metal(Material.steel, roughness: 0.2)
        var cases: [(String, Material)] = []
        func add(_ name: String, _ change: (inout Material) -> Void) {
            var m = plain
            change(&m)
            cases.append((name, m))
        }
        add("baseColor above 1") { $0.baseColor = [1.2, 0.5, 0.5] }
        add("metallic below 0") { $0.metallic = -0.1 }
        add("roughness above 1") { $0.roughness = 1.5 }
        add("reflectance below 0") { $0.reflectance = -1 }
        add("anisotropy above 1") { $0.anisotropy = 2 }
        add("negative film") { $0.filmThickness = -5 }
        add("film not a number") { $0.filmThickness = .nan }
        add("negative absorption") { $0.absorption = [0.5, -1, 0.5] }
        add("absorption not a number") { $0.absorption = [.nan, 1, 1] }
        add("fluorescence above 1") { $0 = $0.clear(absorption: [1, 1, 1], fluorescence: 1.5) }
        add("fluorescence on an opaque material") { $0.fluorescence = 0.3 }
        for (name, m) in cases { #expect(!m.problems.isEmpty, "\(name) not caught") }
    }
}

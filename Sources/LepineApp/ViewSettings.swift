import Foundation
import Movement
import Renderer

/// The menu settings (all in the View menu until step 14a-2, hence the name) kept between
/// launches: their keys in the app's user defaults and their defaults. The menus read and write
/// them through `@AppStorage` with these keys; the control channel (`RemoteControl`, step 10)
/// reads and writes the same keys, and `@AppStorage` picks the
/// change up, so a setting changed either way shows in the menu and is kept.
///
/// The defaults are registered at start-up (`register()`), so a key never set reads the same
/// default in both places. `LepineApp`'s `@AppStorage` lines repeat them, as SwiftUI requires.
enum ViewSettings {
    static let dial = "dialStyle"
    static let showsFrame = "showsFrame"
    static let cotesDeGeneve = "cotesDeGeneve"
    static let perlage = "perlage"
    static let circularGraining = "circularGraining"
    static let bluing = "bluing"
    static let rayTracing = "rayTracing"
    static let reflections = "reflections"
    static let lampShadows = "lampShadows"
    static let movingLight = "movingLight"
    static let denoiser = "denoiser"
    static let ambientOcclusion = "ambientOcclusion"
    static let antialiasing = "antialiasing"
    static let aperture = "aperture"
    static let showsStatistics = "showsStatistics"
    static let frameRate = "frameRate"
    static let rayTracingPaths = "rayTracingPaths"
    static let resolutionScaling = "resolutionScaling"

    /// Each key's default, as stored: a Bool, or an enum's raw value.
    static var defaults: [String: Any] { [
        dial: Dial.defaultStyle.rawValue,
        showsFrame: true,
        cotesDeGeneve: true,
        perlage: true,
        circularGraining: true,
        bluing: true,
        rayTracing: true,
        reflections: true,
        lampShadows: true,
        movingLight: false,
        denoiser: LiveDenoiser.accumulation.rawValue,
        ambientOcclusion: true,
        antialiasing: true,
        aperture: Aperture.off.rawValue,
        showsStatistics: false,
        frameRate: FrameRate.defaultRate.rawValue,
        rayTracingPaths: RayTracingPaths.fillGPU.rawValue,
        resolutionScaling: ResolutionScaling.defaultChoice.rawValue,
    ] }

    /// The finishes' keys, in `Finishes.names`' order.
    static let finishKeys: [(key: String, finish: Finishes)] = [
        (cotesDeGeneve, .cotesDeGeneve), (perlage, .perlage), (circularGraining, .circularGraining), (bluing, .bluing),
    ]

    static func register(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: Self.defaults)
    }
}

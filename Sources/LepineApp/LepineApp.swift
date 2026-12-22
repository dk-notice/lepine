import AppKit
import Movement
import Renderer
import SwiftUI

/// The window app: one window showing the movement, Lepine → About Lepine with the version and
/// credits, File → Export Video… writing a movie (step 17b), and the settings in menus by what
/// they change (step 14a-2):
/// - View: Reset View bringing the camera back, Show Statistics for frame rate and GPU time.
/// - Movement: Dial, Frame (the plates and bridges) and Finishes (each machined finish and the bluing).
/// - Lighting: Ray Tracing, Lamp Shadows, Moving Light, Ambient Occlusion and Denoiser, choosing how
///   it is lit.
/// - Image: Antialiasing smoothing edges, Depth of Field choosing the lens's aperture.
/// - Time: the speeds, slow motion to fast motion and Paused, with Faster and Slower.
/// - Performance: Frame Rate capping the frames drawn a second, Ray Tracing Paths filling the GPU
///   or tracing one path a pixel, Resolution Scaling tracing a smaller picture for MetalFX to enlarge.
/// With `--control`, the same can be done by text over a local socket (`RemoteControl`, step 10).
struct LepineApp: App {
    /// The window's size on first launch, in points; also `--render`'s default size in pixels.
    nonisolated static let defaultSize = (width: 1280, height: 800)

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    /// The dial drawn in every window, kept between launches (in the app's user defaults).
    @AppStorage(ViewSettings.dial) private var dial = Dial.defaultStyle
    /// Whether the plates and bridges are drawn: on by default; off shows the bare train, which
    /// the bridges mostly cover from the back. Kept between launches.
    @AppStorage(ViewSettings.showsFrame) private var showsFrame = true
    /// Which machined finishes are drawn (step 7c-1): each on by default; off shows that part
    /// plain, for comparison. Kept between launches.
    @AppStorage(ViewSettings.cotesDeGeneve) private var cotesDeGeneve = true
    @AppStorage(ViewSettings.perlage) private var perlage = true
    @AppStorage(ViewSettings.circularGraining) private var circularGraining = true
    @AppStorage(ViewSettings.bluing) private var bluing = true
    /// Whether the window ray-traces (step 7b-2): on by default; off shows the step 7a studio
    /// light alone. Kept between launches.
    @AppStorage(ViewSettings.rayTracing) private var rayTracing = true
    /// With ray tracing: parts seen in reflections (Shadows and Reflections, the default) or only
    /// darkening (Shadows) (step 13a). Kept between launches.
    @AppStorage(ViewSettings.reflections) private var reflections = true
    /// The lamps' cast shadows: with ray tracing, shadow rays aimed at the studio's lamps (step
    /// 13a); without, shadow maps of its lamps and softbox (step 13b-1). On by default (owner,
    /// 2026-12-07). Kept between launches.
    @AppStorage(ViewSettings.lampShadows) private var lampShadows = true
    /// Whether the studio turns slowly about the movement's axis (step 15, `MovingLight`): off by
    /// default (owner, 2026-12-07), since a moving light keeps the ray tracing's long averaging
    /// from settling. Kept between launches.
    @AppStorage(ViewSettings.movingLight) private var movingLight = false
    /// How a ray-traced frame's grain is cleaned up; accumulation by default (owner,
    /// 2026-12-05). Kept between launches.
    @AppStorage(ViewSettings.denoiser) private var denoiser = LiveDenoiser.accumulation
    /// Whether the picture without ray tracing gets screen-space ambient occlusion (step 7b-3): on
    /// by default; off shows the plain step 7a light, for comparison. Kept between launches.
    @AppStorage(ViewSettings.ambientOcclusion) private var ambientOcclusion = true
    /// Whether edges are smoothed by temporal antialiasing (step 7d-1): on by default; off shows
    /// the jagged edges, for comparison. Kept between launches.
    @AppStorage(ViewSettings.antialiasing) private var antialiasing = true
    /// Depth of field (step 7d-2): off by default (owner, 2026-12-06), or an f-number. Kept
    /// between launches.
    @AppStorage(ViewSettings.aperture) private var aperture = Aperture.off
    /// Whether the window shows frames per second, GPU time a frame, the lighting and the
    /// drawable's size in a corner: off by default, a debugging aid. Kept between launches.
    @AppStorage(ViewSettings.showsStatistics) private var showsStatistics = false
    /// The most frames a second the window draws (step 11a): 120 by default. Kept between launches.
    @AppStorage(ViewSettings.frameRate) private var frameRate = FrameRate.defaultRate
    /// How many ray-traced paths a pixel each window frame traces (step 12b): as many as fit by
    /// default, or one. Kept between launches.
    @AppStorage(ViewSettings.rayTracingPaths) private var rayTracingPaths = RayTracingPaths.fillGPU
    /// Whether a ray-traced frame is traced smaller and enlarged by MetalFX (step 14a): Dynamic by
    /// default, only when the frame rate falls well short (owner, 2026-12-07). Kept between launches.
    @AppStorage(ViewSettings.resolutionScaling) private var resolutionScaling = ResolutionScaling.defaultChoice
    /// Real time, slower, faster or paused, one clock for every window so they all show the same time. Not
    /// kept between launches: Lepine always opens showing the real time.
    @State private var clock = WatchClock()
    /// One renderer and one scene, shared by every window. Created once; if Metal can't start,
    /// the window says why instead of staying blank.
    private let drawing = Result { () throws -> (FrameRenderer, MovementScene) in
        let renderer = try FrameRenderer()
        return (renderer, try MovementScene(renderer: renderer))
    }

    /// Lighting → Ray Tracing's three choices, kept as two settings so the older on/off one stays
    /// as it was (and `set ray-tracing` with it).
    private enum RayTracingChoice: Hashable { case off, shadows, shadowsAndReflections }

    private var rayTracingChoice: Binding<RayTracingChoice> {
        Binding(get: { rayTracing ? (reflections ? .shadowsAndReflections : .shadows) : .off },
                set: { choice in
                    rayTracing = choice != .off
                    if choice != .off { reflections = choice == .shadowsAndReflections }
                })
    }

    private var finishes: Finishes {
        var finishes: Finishes = []
        if cotesDeGeneve { finishes.insert(.cotesDeGeneve) }
        if perlage { finishes.insert(.perlage) }
        if circularGraining { finishes.insert(.circularGraining) }
        if bluing { finishes.insert(.bluing) }
        return finishes
    }

    /// From the moment the frames on screen were posed for, not from now, so the hands don't step
    /// back (`WindowRenderer.latestPosedDate`).
    private func changeSpeed(to speed: WatchClock.Speed) {
        clock.setSpeed(speed, at: max(Date(), WindowRenderer.latestPosedDate))
    }

    var body: some Scene {
        // The id names the window's saved size and place. Without it, macOS saves them under the
        // contents' full Swift type, so any change to the view below forgot them.
        WindowGroup("Lepine", id: "main") {
            switch drawing {
            case .success(let (renderer, scene)):
                MovementView(renderer: renderer, scene: scene, dial: dial, showsFrame: showsFrame,
                             finishes: finishes,
                             lighting: rayTracing ? .live(denoiser) : ambientOcclusion ? .studioWithOcclusion : .studio,
                             antialiasing: antialiasing, aperture: aperture, frameRate: frameRate,
                             rayTracingPaths: rayTracingPaths, resolutionScaling: resolutionScaling,
                             effects: LightingEffects(reflections: reflections, lampShadows: lampShadows),
                             movingLight: movingLight,
                             showsStatistics: showsStatistics, clock: clock)
                    .ignoresSafeArea()
                    // Away from real time the hands don't show the real time: the title says why.
                    .navigationTitle(clock.speed == .realTime ? "Lepine" : "Lepine — \(clock.speed.title)")
                    // The control channel's `set speed`, by the same route as the Time menu.
                    .onReceive(NotificationCenter.default.publisher(for: .setSpeed)) { notification in
                        guard let raw = notification.userInfo?["speed"] as? Double,
                              let speed = WatchClock.Speed(rawValue: raw) else { return }
                        changeSpeed(to: speed)
                    }
            case .failure(let error):
                Text("Lepine can't draw: \(String(describing: error))")
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .defaultSize(width: CGFloat(Self.defaultSize.width), height: CGFloat(Self.defaultSize.height))
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Lepine") { AboutPanel.show() }
            }
            // A movie of the front window's view (step 17b): `VideoExportSheet`.
            CommandGroup(after: .saveItem) {
                Button("Export Video…") { VideoExportSheet.show() }
                    .keyboardShortcut("e")
            }
            // The View menu keeps the camera and the overlay, above the full-screen item; the
            // settings sit in menus of their own after it, grouped by what they change (step 14a-2).
            CommandGroup(before: .toolbar) {
                Button("Reset View") { NotificationCenter.default.post(name: .resetView, object: nil) }
                    .keyboardShortcut("0")
                Toggle("Show Statistics", isOn: $showsStatistics)
                Divider()
            }
            // What is drawn of the movement; the calibre choice joins it once there is a second one.
            CommandMenu("Movement") {
                Picker("Dial", selection: $dial) {
                    Text("Ring (Open Center)").tag(Dial.Style.ring)
                    Text("Full").tag(Dial.Style.full)
                    Text("None").tag(Dial.Style.none)
                }
                Toggle("Frame", isOn: $showsFrame)
                Menu("Finishes") {
                    Toggle("Côtes de Genève", isOn: $cotesDeGeneve)
                    Toggle("Perlage", isOn: $perlage)
                    Toggle("Circular Graining", isOn: $circularGraining)
                    Toggle("Blued Steel", isOn: $bluing)
                }
            }
            CommandMenu("Lighting") {
                Picker("Ray Tracing", selection: rayTracingChoice) {
                    Text("Off").tag(RayTracingChoice.off)
                    Text("Shadows").tag(RayTracingChoice.shadows)
                    Text("Shadows and Reflections").tag(RayTracingChoice.shadowsAndReflections)
                }
                // With ray tracing, aimed shadow rays (step 13a); without, shadow maps (step 13b-1).
                Toggle("Lamp Shadows", isOn: $lampShadows)
                Toggle("Moving Light", isOn: $movingLight)
                Toggle("Ambient Occlusion", isOn: $ambientOcclusion)
                    .disabled(rayTracing)
                Picker("Denoiser", selection: $denoiser) {
                    Text("Accumulation").tag(LiveDenoiser.accumulation)
                    Text("MetalFX").tag(LiveDenoiser.metalFX)
                    Text("None").tag(LiveDenoiser.none)
                }
                .disabled(!rayTracing)
            }
            CommandMenu("Image") {
                Toggle("Antialiasing", isOn: $antialiasing)
                Picker("Depth of Field", selection: $aperture) {
                    Text("Off").tag(Aperture.off)
                    Text("f/16").tag(Aperture.f16)
                    Text("f/8").tag(Aperture.f8)
                    Text("f/4").tag(Aperture.f4)
                }
            }
            CommandMenu("Time") {
                // Slowest to fastest, then Paused (step 13c), listed in the menu itself rather than a
                // submenu; Faster and Slower step along the same order.
                Picker("Speed", selection: Binding(get: { clock.speed }, set: { changeSpeed(to: $0) })) {
                    ForEach(WatchClock.Speed.allCases.filter { $0 != .stopped }, id: \.self) { speed in
                        Text(speed.title).tag(speed)
                    }
                    Divider()
                    Text(WatchClock.Speed.stopped.title).tag(WatchClock.Speed.stopped)
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Divider()
                Button("Faster") { if let faster = clock.speed.faster { changeSpeed(to: faster) } }
                    .keyboardShortcut("]")
                    .disabled(clock.speed.faster == nil)
                Button("Slower") { if let slower = clock.speed.slower { changeSpeed(to: slower) } }
                    .keyboardShortcut("[")
                    .disabled(clock.speed.slower == nil)
            }
            CommandMenu("Performance") {
                Picker("Frame Rate", selection: $frameRate) {
                    Text("120 fps").tag(FrameRate.fps120)
                    Text("60 fps").tag(FrameRate.fps60)
                    Text("30 fps").tag(FrameRate.fps30)
                }
                Picker("Ray Tracing Paths", selection: $rayTracingPaths) {
                    Text("Fill the GPU").tag(RayTracingPaths.fillGPU)
                    Text("One a Frame").tag(RayTracingPaths.one)
                }
                .disabled(!rayTracing)
                // With the accumulation only: MetalFX's denoiser and None stay full size (step 14a).
                Picker("Resolution Scaling", selection: $resolutionScaling) {
                    Text("Off").tag(ResolutionScaling.off)
                    Text("Dynamic").tag(ResolutionScaling.dynamic)
                    Text("50%").tag(ResolutionScaling.half)
                    Text("33%").tag(ResolutionScaling.third)
                }
                .disabled(!rayTracing || denoiser != .accumulation)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Run from `swift run` there is no app bundle, so macOS would treat Lepine as a
        // background tool: no Dock icon and the window behind the terminal. Make it a normal app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if let path = LepineMain.controlSocketPath { RemoteControl.start(at: path) }
    }

    /// Quitting while a movie is written cancels it and waits for its partial file to be
    /// removed, so nothing half-made is left beside the target (step 17b).
    /// (A movie started from the sheet keeps the sheet up, and AppKit doesn't quit with a sheet
    /// open: its Cancel comes first.)
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let export = VideoExport.latest, export.isWriting else { return .terminateNow }
        export.cancel()
        // Once, however many times Quit is chosen while it stops.
        if !quitWaitsForMovie {
            quitWaitsForMovie = true
            export.whenEnded { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        return .terminateLater
    }

    private var quitWaitsForMovie = false

    func applicationWillTerminate(_ notification: Notification) {
        RemoteControl.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

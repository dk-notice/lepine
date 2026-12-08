import AppKit
import Renderer

/// The statistics shown in a corner of the window (View → Show Statistics): frames per second,
/// the GPU's time a frame, the GPU's and the app's readings from the Mac (`MacReadings`), the
/// lighting and the drawable's size. A label on top of the Metal
/// view, so it stays put in full screen and costs nothing in the frame itself.
final class StatisticsOverlay: NSView {
    private let label = NSTextField(labelWithString: "Measuring…")

    init() {
        super.init(frame: .zero)
        // A dark rounded backing so the text reads over bright parts as well as the background.
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.6).cgColor
        layer?.cornerRadius = 6
        translatesAutoresizingMaskIntoConstraints = false
        label.textColor = .white
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        label.maximumNumberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }

    /// Puts the overlay in the bottom left corner of `view` (the window's title bar can cover the
    /// top).
    func place(in view: NSView) {
        view.addSubview(self)
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
        ])
    }

    /// The overlay's text, one line each: e.g. "120 fps", "GPU 4.5 ms, slowest 6.1 ms",
    /// "GPU 97% busy, 1578 MHz, 42.3 W", "GPU memory 1.21 GB, app CPU 14%",
    /// "Ray-traced, accumulation, 3 paths, antialiased, f/8", "2560 × 1600 px". The Mac's
    /// readings (step 14a-3) show "–" where macOS gave none. The paths a pixel
    /// each frame traces when ray tracing (step 12b), and the share of the width and height traced
    /// when Performance → Resolution Scaling scales it, "1 path at 70%" (step 14a). "Antialiased" when the
    /// window's temporal antialiasing runs: not with MetalFX, which smooths edges itself, nor with
    /// no denoiser, which shows the raw grain. The aperture when depth of field is on.
    static func text(for summary: FrameStatistics.Summary, lighting: Lighting, paths: Int = 1, scale: Double = 1,
                     antialiasing: Bool,
                     aperture: Aperture = .off, drawableSize: CGSize,
                     readings: MacReadings.Reading = MacReadings.Reading()) -> String {
        let fps = String(format: "%.0f fps", summary.framesPerSecond)
        let gpu: String
        if let mean = summary.meanGPUTime, let slowest = summary.slowestGPUTime {
            gpu = String(format: "GPU %.1f ms, slowest %.1f ms", mean * 1000, slowest * 1000)
        } else {
            gpu = "GPU –"
        }
        let size = "\(Int(drawableSize.width)) × \(Int(drawableSize.height)) px"
        let antialiased = antialiasing && lighting != .live(.metalFX) && lighting != .live(.none)
        let lens = aperture == .off ? "" : ", " + aperture.rawValue
        var traced = if case .live = lighting { paths == 1 ? ", 1 path" : ", \(paths) paths" } else { "" }
        if case .live = lighting, scale < 1 { traced += " at \(percent(scale))" }
        return [fps, gpu, gpuLine(readings), memoryLine(readings),
                name(of: lighting) + traced + (antialiased ? ", antialiased" : "") + lens, size]
            .joined(separator: "\n")
    }

    /// "GPU 97% busy, 1578 MHz, 42.3 W", each "–" if missing.
    nonisolated static func gpuLine(_ readings: MacReadings.Reading) -> String {
        let busy = readings.gpuBusy.map { "\(Int(($0 * 100).rounded()))%" } ?? "–"
        let clock = readings.gpuMHz.map { String(format: "%.0f MHz", $0) } ?? "– MHz"
        let watts = readings.gpuWatts.map { String(format: "%.1f W", $0) } ?? "– W"
        return "GPU \(busy) busy, \(clock), \(watts)"
    }

    /// "GPU memory 1.21 GB, app CPU 14%" (binary units, as Activity Monitor shows memory).
    nonisolated static func memoryLine(_ readings: MacReadings.Reading) -> String {
        let memory = readings.gpuMemory.map { bytes in
            bytes >= 1 << 30 ? String(format: "%.2f GB", Double(bytes) / Double(1 << 30))
                : String(format: "%.0f MB", Double(bytes) / Double(1 << 20))
        } ?? "–"
        let cpu = readings.appCPU.map { "\(Int(($0 * 100).rounded()))%" } ?? "–"
        return "GPU memory \(memory), app CPU \(cpu)"
    }

    /// The readings as the control channel's `stats` gives them, each left out if missing:
    /// `gpu-busy 97 gpu-mhz 1578 gpu-w 42.3 gpu-memory-mb 1239 app-cpu 14` (percentages).
    nonisolated static func readingsFields(_ readings: MacReadings.Reading) -> [String] {
        [readings.gpuBusy.map { String(format: "gpu-busy %.0f", $0 * 100) },
         readings.gpuMHz.map { String(format: "gpu-mhz %.0f", $0) },
         readings.gpuWatts.map { String(format: "gpu-w %.1f", $0) },
         readings.gpuMemory.map { String(format: "gpu-memory-mb %.0f", Double($0) / Double(1 << 20)) },
         readings.appCPU.map { String(format: "app-cpu %.0f", $0 * 100) }].compactMap { $0 }
    }

    /// A scale as a whole percentage: "70%", "33%".
    static func percent(_ scale: Double) -> String {
        "\(Int((scale * 100).rounded()))%"
    }

    static func name(of lighting: Lighting) -> String {
        switch lighting {
        case .studio: "Studio light"
        case .studioWithOcclusion: "Ambient occlusion"
        case .rayTraced(let samples): "Ray-traced, \(samples) samples"
        case .live(.accumulation): "Ray-traced, accumulation"
        case .live(.metalFX): "Ray-traced, MetalFX"
        case .live(.none): "Ray-traced, no denoiser"
        }
    }
}

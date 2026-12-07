import AppKit
import Renderer

/// The statistics shown in a corner of the window (View → Show Statistics): frames per second,
/// the GPU's time a frame, the lighting and the drawable's size. A label on top of the Metal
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
    /// "Ray-traced, accumulation, 3 paths, antialiased, f/8", "2560 × 1600 px". The paths a pixel
    /// each frame traces when ray tracing (step 12b), and the share of the width and height traced
    /// when Performance → Resolution Scaling scales it, "1 path at 70%" (step 14a). "Antialiased" when the
    /// window's temporal antialiasing runs: not with MetalFX, which smooths edges itself, nor with
    /// no denoiser, which shows the raw grain. The aperture when depth of field is on.
    static func text(for summary: FrameStatistics.Summary, lighting: Lighting, paths: Int = 1, scale: Double = 1,
                     antialiasing: Bool,
                     aperture: Aperture = .off, drawableSize: CGSize) -> String {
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
        return [fps, gpu, name(of: lighting) + traced + (antialiased ? ", antialiased" : "") + lens, size]
            .joined(separator: "\n")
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

import AppKit
import Movement
import Renderer
import SwiftUI

/// File → Export Video… (⌘E, step 17b): a sheet on the front window with the movie's length,
/// frame rate, size, speed, camera turns, quality and format, an estimate of its frames, time and
/// file size, then a save panel. The movie starts from the window's moment, camera and settings
/// as they are when Export… is clicked (`VideoExportChoices`) and is written by 17a's
/// `Movie.write`. While it writes, the sheet shows its progress and Cancel, and the window holds
/// still (`VideoExport`). Laid out after Antikythera's Export Video sheet (MIT, same owner).
struct VideoExportSheet: View {
    let window: WindowRenderer
    let close: () -> Void

    @State private var choices: VideoExportChoices
    /// The movie this sheet started, while writing and after.
    @State private var export: VideoExport?
    /// Why the last Export… was refused.
    @State private var problem: String?
    /// Trial timings for the chosen quality and size; nil while measuring.
    @State private var estimate: Result<ExportEstimate, Error>?

    init(window: WindowRenderer, close: @escaping () -> Void) {
        self.window = window
        self.close = close
        _choices = State(initialValue: VideoExportChoices(speed: window.clock.speed))
    }

    /// Opens the sheet on the front window, unless it already has one.
    @MainActor static func show() {
        guard let (window, renderer) = try? FrontWindow.find(), window.attachedSheet == nil else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        sheet.contentViewController = NSHostingController(rootView: VideoExportSheet(window: renderer) { [weak window, weak sheet] in
            if let window, let sheet { window.endSheet(sheet) }
        })
        window.beginSheet(sheet)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Export Video").font(.headline)
            if let export, export.isWriting {
                progress(export)
            } else {
                form
                Text(estimateText).foregroundStyle(.secondary).monospacedDigit()
                if let outcome = export?.outcome { result(outcome) }
                if let problem { Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                HStack {
                    Spacer()
                    Button("Close", action: close)
                        .keyboardShortcut(.cancelAction)
                    Button("Export…", action: exportMovie)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
        // Measured again when the quality or size changes, after a pause so clicking through the
        // sizes doesn't render each one; the trial frames hold up the window for a moment.
        .task(id: "\(choices.quality) \(choices.width)x\(choices.height)") {
            estimate = nil
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, !VideoExport.isWriting, let movie = sampleMovie() else { return }
            estimate = Result { try ExportEstimate.measure(movie, renderer: window.renderer, scene: window.scene) }
        }
    }

    private var form: some View {
        Form {
            TextField("Length (seconds)", value: $choices.seconds, format: .number)
            Picker("Frame rate", selection: $choices.framesPerSecond) {
                ForEach(VideoExportChoices.frameRates, id: \.self) { Text("\($0) a second").tag($0) }
            }
            Picker("Size", selection: Binding(get: { "\(choices.width)x\(choices.height)" }, set: { tag in
                if let size = VideoExportChoices.sizes.first(where: { "\($0.width)x\($0.height)" == tag }) {
                    (choices.width, choices.height) = size
                }
            })) {
                ForEach(VideoExportChoices.sizes, id: \.width) { size in
                    // Verbatim: a number in a Text would be shown with a thousands separator.
                    Text(verbatim: "\(size.width) × \(size.height)").tag("\(size.width)x\(size.height)")
                }
            }
            Picker("Speed", selection: Binding(get: { choices.speed ?? .realTime }, set: { choices.speed = $0 })) {
                ForEach(WatchClock.Speed.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            TextField("Turns round", value: $choices.orbit, format: .number)
                .help("How many times the camera circles the movement during the movie; 0 keeps it still")
            Picker("Quality", selection: $choices.quality) {
                ForEach(VideoExportChoices.Quality.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("Format", selection: $choices.codec) {
                ForEach(Movie.Codec.allCases, id: \.self) { Text($0.label).tag($0) }
            }
        }
    }

    /// "300 frames · about 1 min 32 s · about 21 MB", from the window as it is now.
    private var estimateText: String {
        guard let movie = sampleMovie() else { return "Starts from the window's time, camera and settings." }
        var parts = ["\(movie.frameCount) frames"]
        switch estimate {
        case .success(let timing)?: parts.append(ExportEstimate.durationText(timing.seconds(for: movie)))
        case .failure?: parts.append("time unknown")
        case nil: parts.append("timing…")
        }
        parts.append(ExportEstimate.sizeText(ExportEstimate.bytes(for: movie)))
        return parts.joined(separator: " · ")
    }

    /// The movie the choices would make now, to a stand-in path with the right extension (so the
    /// path is the only thing left unchecked before the save panel); nil if the choices can't make one.
    private func sampleMovie() -> Movie? {
        guard choices.problem == nil, let start = window.videoStart() else { return nil }
        let movie = choices.movie(from: start, output: "/movie." + choices.fileExtension)
        return movie.problem == nil ? movie : nil
    }

    private func progress(_ export: VideoExport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(URL(fileURLWithPath: export.movie.picture.output).lastPathComponent)
            ProgressView(value: Double(export.framesDone), total: Double(export.movie.frameCount))
            Text("\(export.framesDone) of \(export.movie.frameCount) frames"
                 + (export.secondsLeft.map { " · " + ExportEstimate.durationText($0) + " left" } ?? ""))
                .monospacedDigit()
            Text("The window holds still until the movie is done.").foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { export.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    @ViewBuilder
    private func result(_ outcome: VideoExport.Outcome) -> some View {
        let path = export?.movie.picture.output ?? ""
        switch outcome {
        case .finished:
            HStack {
                Text("Saved \(URL(fileURLWithPath: path).lastPathComponent)")
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
            }
        case .cancelled:
            Text("Cancelled: nothing was kept.")
        case .failed(let message):
            Text("Failed: \(message)").foregroundStyle(.red)
        }
    }

    /// Checks everything but the path, asks where to save, then starts the movie from the window
    /// as it is now.
    private func exportMovie() {
        problem = nil
        if let early = choices.problem {
            problem = "The movie can't be made: \(early)."
            return
        }
        guard let start = window.videoStart() else {
            problem = "The window hasn't drawn a frame yet."
            return
        }
        if let early = choices.movie(from: start, output: "/movie." + choices.fileExtension).problem {
            problem = "The movie can't be made: \(early)."
            return
        }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Lepine." + choices.fileExtension
        panel.allowedContentTypes = [choices.codec == .prores ? .quickTimeMovie : .mpeg4Movie]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // The window's moment when the movie starts, not when the sheet opened.
        guard let now = window.videoStart() else { return }
        do {
            export = try VideoExport.start(choices.movie(from: now, output: url.path),
                                           renderer: window.renderer, scene: window.scene)
        } catch {
            problem = String(describing: error)
        }
    }
}

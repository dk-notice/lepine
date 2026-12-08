import AppKit
import Foundation
import Movement
import Renderer

/// Carries out the control channel's commands (step 10) on the running app: what the menus,
/// the mouse and the statistics overlay do, by text, so the real window can be checked and
/// measured without clicking. `ControlCommand` reads a line, this does it and words the reply.
///
/// Commands act on the main window (the one in front), or on the first Lepine window when none
/// is in front (the app in the background). Settings go through the app's user defaults
/// (`ViewSettings`), exactly as the menu's do, so the menu shows the change and it is kept.
@MainActor
enum RemoteControl {
    /// The listener while `--control` is on; nil otherwise. Set once at start-up.
    static var channel: ControlChannel?

    /// Where it listens unless `--control` names a path: in the user's own temporary folder,
    /// which only their account can open.
    nonisolated static var defaultSocketPath: String {
        FileManager.default.temporaryDirectory.appendingPathComponent("lepine-control.sock").path
    }

    /// Starts listening at `path`, saying where on standard error (or why it couldn't: the app
    /// runs on without it).
    static func start(at path: String) {
        do {
            channel = try ControlChannel(path: path, timeout: { ControlCommand.replyTimeout(for: $0) }) { line in
                await reply(to: line)
            }
            FileHandle.standardError.write(Data("Lepine: listening for control commands on \(path)\n".utf8))
        } catch {
            FileHandle.standardError.write(Data("Lepine: no control channel: \(error)\n".utf8))
        }
    }

    static func stop() {
        channel?.close()
    }

    /// The reply to one line: a result, "ok", or "error: …".
    static func reply(to line: String) async -> String {
        do {
            return try await run(try ControlCommand.parse(line))
        } catch let error as ControlError {
            return "error: \(error.message)"
        } catch {
            return "error: \(error)"
        }
    }

    private static func run(_ command: ControlCommand) async throws -> String {
        switch command {
        case .stats, .frames, .screenshot, .record, .still:
            // These need the window drawing, which holds still while a movie is written.
            if VideoExport.isWriting { throw ControlError("the window holds still while a movie is written") }
        default: break
        }
        switch command {
        case .help:
            return ControlCommand.helpText
        case .get(let option?):
            return try value(of: option)
        case .get(nil):
            return try ControlOption.allCases.map { "\($0.rawValue)=\(try value(of: $0))" }.joined(separator: " ")
        case .set(let option, let value):
            try set(option, to: value)
            return "ok"
        case .stats:
            guard let (summary, size, time, readings) = try window().renderer.latestStatistics else {
                throw ControlError("no frames measured yet")
            }
            // A window that stopped drawing (hidden, on another Space) would otherwise report its
            // last numbers as if they were current.
            guard ProcessInfo.processInfo.systemUptime - time < 2 else {
                throw ControlError("no frames drawn in the last 2 s (is the window hidden?)")
            }
            var parts = [String(format: "fps %.1f", summary.framesPerSecond)]
            if let mean = summary.meanGPUTime, let slowest = summary.slowestGPUTime {
                parts.append(String(format: "gpu-ms %.2f slowest-ms %.2f", mean * 1000, slowest * 1000))
            }
            parts.append("size \(Int(size.width))x\(Int(size.height))")
            parts.append("paths \(try window().renderer.liveSamplesPerPixel)")
            parts.append("scale \(StatisticsOverlay.percent(try window().renderer.liveScale))")
            parts.append("failed \(summary.failedFrames) bad-paths \(summary.badPaths)")
            parts += StatisticsOverlay.readingsFields(readings)
            parts.append("thermal \(FrameCheck.thermalText(ProcessInfo.processInfo.thermalState))")
            let passes = FrameCheck.passesText(summary.passes)
            if !passes.isEmpty { parts.append(passes) }
            return parts.joined(separator: " ")
        case .frames(let seconds):
            let (window, renderer) = try window()
            guard !window.isMiniaturized else { throw ControlError("the window is minimized") }
            guard let (report, elapsed, rate) = await renderer.checkFrames(for: Double(seconds)) else {
                throw ControlError("a frame check is already running")
            }
            guard report.frames > 0 else { throw ControlError("no frames drawn (is the window hidden?)") }
            return FrameCheck.text(for: report, seconds: elapsed, rate: rate,
                                   thermal: ProcessInfo.processInfo.thermalState)
        case .camera(nil):
            let camera = try window().renderer.camera
            return String(format: "yaw %.4f pitch %.4f distance %.3f target %.3f %.3f %.3f",
                          camera.yaw, camera.pitch, camera.distance,
                          camera.target.x, camera.target.y, camera.target.z)
        case .camera(let change?):
            let renderer = try window().renderer
            var camera = renderer.camera
            if let yaw = change.yaw { camera.yaw = yaw }
            if let pitch = change.pitch { camera.pitch = pitch }
            if let distance = change.distance { camera.distance = distance }
            if let target = change.target { camera.target = target }
            renderer.camera = camera.clamped()
            return "ok"
        case .resetView:
            try window().renderer.camera = .back
            return "ok"
        case .screenshot(let path):
            let (window, renderer) = try window()
            // A minimized window draws nothing, so its next frame would never come.
            guard !window.isMiniaturized else { throw ControlError("the window is minimized") }
            let captured = await withCheckedContinuation { continuation in
                renderer.captureNextFrame { continuation.resume(returning: $0) }
            }
            guard let image = captured else { throw ControlError("the frame failed on the GPU") }
            // Off the main thread: a full-screen PNG takes long enough to drop frames.
            let written = await Task.detached { (try? image.writePNG(to: URL(fileURLWithPath: path))) != nil }.value
            guard written else { throw ControlError("couldn't write \(path)") }
            return "ok \(image.width)x\(image.height) \(path)"
        case .record(let count, let folder):
            let (window, renderer) = try window()
            guard !window.isMiniaturized else { throw ControlError("the window is minimized") }
            do {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            } catch {
                throw ControlError("couldn't make \(folder)")
            }
            let frames = AsyncStream<(Int, OffscreenImage?)> { continuation in
                let started = renderer.recordFrames(count) { number, image in
                    continuation.yield((number, image))
                    if number == count - 1 { continuation.finish() }
                }
                if !started { continuation.finish() }
            }
            // Each PNG written off the main thread as its frame arrives, so the window keeps drawing.
            var size = ""
            let written = await withTaskGroup(of: Bool.self) { group in
                var received = 0, failed = false
                for await (number, captured) in frames {
                    received += 1
                    guard let image = captured else {
                        failed = true
                        continue
                    }
                    size = "\(image.width)x\(image.height)"
                    let url = URL(fileURLWithPath: folder).appendingPathComponent(String(format: "frame-%03d.png", number))
                    group.addTask { (try? image.writePNG(to: url)) != nil }
                }
                var all = received == count
                for await ok in group { all = all && ok }
                return (all, received, failed)
            }
            guard written.1 > 0 else { throw ControlError("a recording is already running") }
            // A frame the GPU failed on (a hang) would be blank: the recording can't be measured.
            guard !written.2 else { throw ControlError("a frame failed on the GPU; record again") }
            guard written.0 else { throw ControlError("couldn't write every frame to \(folder)") }
            return "ok \(count) frames \(size) \(folder)"
        case .still(let samples, let path):
            let image = try window().renderer.renderStill(samplesPerPixel: samples)
            let written = await Task.detached { (try? image.writePNG(to: URL(fileURLWithPath: path))) != nil }.value
            guard written else { throw ControlError("couldn't write \(path)") }
            return "ok \(image.width)x\(image.height) \(path) gpu-ms " + String(format: "%.1f", image.gpuTime * 1000)
        case .time:
            return timeText(try window().renderer.clock.time(at: Date()).secondsSinceMidnight)
        case .video(let choices, let path):
            let renderer = try window().renderer
            if let problem = choices.problem { throw ControlError(problem) }
            guard let start = renderer.videoStart() else { throw ControlError("no frame drawn yet") }
            let movie = choices.movie(from: start, output: path)
            do {
                _ = try VideoExport.start(movie, renderer: renderer.renderer, scene: renderer.scene)
            } catch {
                throw ControlError(String(describing: error))
            }
            return "writing \(movie.summary) to \(path)"
        case .videoStatus:
            return VideoExport.latest?.status ?? "no movie written yet"
        case .videoCancel:
            guard let export = VideoExport.latest, export.isWriting else { throw ControlError("no movie is being written") }
            export.cancel()
            return "cancelling \(export.movie.picture.output)"
        }
    }

    /// Seconds since midnight as `time` replies, HH:MM:SS.mmm. Rounded to whole milliseconds
    /// before splitting, so 59.9996 s never shows as "60.000".
    nonisolated static func timeText(_ seconds: Double) -> String {
        let ms = Int((seconds * 1000).rounded()) % 86_400_000
        return String(format: "%02ld:%02ld:%02ld.%03ld", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }

    // MARK: Options

    private static var defaults: UserDefaults { .standard }

    private static func value(of option: ControlOption) throws -> String {
        func onOff(_ key: String) -> String { defaults.bool(forKey: key) ? "on" : "off" }
        switch option {
        case .dial: return defaults.string(forKey: ViewSettings.dial) ?? ""
        case .frame: return onOff(ViewSettings.showsFrame)
        case .finishes:
            let on = ViewSettings.finishKeys.filter { defaults.bool(forKey: $0.key) }.map(\.finish)
            if on.count == ViewSettings.finishKeys.count { return "all" }
            if on.isEmpty { return "none" }
            return Finishes.names.filter { on.contains($0.finish) }.map(\.name).joined(separator: ",")
        case .rayTracing: return onOff(ViewSettings.rayTracing)
        case .reflections: return onOff(ViewSettings.reflections)
        case .lampShadows: return onOff(ViewSettings.lampShadows)
        case .movingLight: return onOff(ViewSettings.movingLight)
        case .denoiser: return defaults.string(forKey: ViewSettings.denoiser) ?? ""
        case .ambientOcclusion: return onOff(ViewSettings.ambientOcclusion)
        case .antialiasing: return onOff(ViewSettings.antialiasing)
        case .depthOfField: return defaults.string(forKey: ViewSettings.aperture) ?? ""
        case .statistics: return onOff(ViewSettings.showsStatistics)
        case .frameRate: return String(defaults.integer(forKey: ViewSettings.frameRate))
        case .speed: return try window().renderer.clock.speed.name
        case .fullscreen: return try window().window.styleMask.contains(.fullScreen) ? "on" : "off"
        case .paths: return defaults.string(forKey: ViewSettings.rayTracingPaths) ?? ""
        case .scaling: return defaults.string(forKey: ViewSettings.resolutionScaling) ?? ""
        case .samples: return String(try window().renderer.liveSamplesPerPixel)
        }
    }

    /// `value` is already checked by `ControlCommand.parse`.
    private static func set(_ option: ControlOption, to value: String) throws {
        let on = value == "on"
        switch option {
        case .dial: defaults.set(value, forKey: ViewSettings.dial)
        case .frame: defaults.set(on, forKey: ViewSettings.showsFrame)
        case .finishes:
            let finishes = Finishes(argument: value) ?? .all
            for (key, finish) in ViewSettings.finishKeys { defaults.set(finishes.contains(finish), forKey: key) }
        case .rayTracing: defaults.set(on, forKey: ViewSettings.rayTracing)
        case .reflections: defaults.set(on, forKey: ViewSettings.reflections)
        case .lampShadows: defaults.set(on, forKey: ViewSettings.lampShadows)
        case .movingLight: defaults.set(on, forKey: ViewSettings.movingLight)
        case .denoiser: defaults.set(value, forKey: ViewSettings.denoiser)
        case .ambientOcclusion: defaults.set(on, forKey: ViewSettings.ambientOcclusion)
        case .antialiasing: defaults.set(on, forKey: ViewSettings.antialiasing)
        case .depthOfField: defaults.set(value, forKey: ViewSettings.aperture)
        case .statistics: defaults.set(on, forKey: ViewSettings.showsStatistics)
        case .frameRate: defaults.set(Int(value), forKey: ViewSettings.frameRate)
        case .speed:
            // The clock is the app's, not a kept setting: the Time menu's own route.
            guard let speed = WatchClock.Speed(name: value) else { return }
            NotificationCenter.default.post(name: .setSpeed, object: nil, userInfo: ["speed": speed.rawValue])
        case .fullscreen:
            let window = try window().window
            if window.styleMask.contains(.fullScreen) != on { window.toggleFullScreen(nil) }
        case .paths: defaults.set(value, forKey: ViewSettings.rayTracingPaths)
        case .scaling: defaults.set(value, forKey: ViewSettings.resolutionScaling)
        case .samples:
            // Not kept: a measuring setting. "auto" hands the count back to Performance → Ray Tracing Paths.
            try window().renderer.fixedSamplesPerPixel = Int(value)
        }
    }

    // MARK: The window

    /// The window commands act on (`FrontWindow`).
    private static func window() throws -> (window: NSWindow, renderer: WindowRenderer) {
        try FrontWindow.find()
    }
}

extension Notification.Name {
    /// The control channel's `set speed`: the app's clock changes speed, as by the Time menu.
    static let setSpeed = Notification.Name("LepineSetSpeed")
}

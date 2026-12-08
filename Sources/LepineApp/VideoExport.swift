import Foundation
import Observation
import Renderer

/// A movie the app is writing or has written (step 17b): how far it has got and how it ended,
/// for File → Export Video…'s sheet, the Dock icon and the control channel's `video status`.
///
/// One at a time for the whole app, since every window shares one renderer. While it writes, the
/// windows hold still (`WindowRenderer`), so the movie has the GPU to itself; the app's main
/// thread draws the frames between handling events, so menus and Cancel answer within a frame's
/// time (owner, 2026-12-08: a still window rather than one drawing a few frames a second).
/// After Antikythera's `VideoExport` (MIT, same owner).
@MainActor @Observable
final class VideoExport {
    enum Outcome: Equatable {
        case finished, cancelled
        case failed(String)
    }

    /// The latest movie started, writing or not; nil before the first.
    private(set) static var latest: VideoExport?

    /// Whether a movie is being written now: the windows hold still while it is.
    static var isWriting: Bool { latest?.isWriting == true }

    let movie: Movie
    var framesDone = 0
    /// Nil while writing.
    private(set) var outcome: Outcome?
    let started = Date()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var whenEnded: [@MainActor () -> Void] = []

    private init(movie: Movie) { self.movie = movie }

    var isWriting: Bool { outcome == nil }

    /// Starts writing `movie` with the shared renderer and scene. Throws if one is already being
    /// written, or for a movie that can't be made.
    static func start(_ movie: Movie, renderer: FrameRenderer, scene: MovementScene) throws -> VideoExport {
        guard !isWriting else { throw MovieWriter.Failure("a movie is already being written") }
        if let problem = movie.problem { throw MovieWriter.Failure(problem) }
        let export = VideoExport(movie: movie)
        latest = export
        DockProgress.show(0)
        export.task = Task {
            var outcome = Outcome.finished
            do {
                // The windows stop at their next frame; let any frame already on the GPU finish
                // before the movie's first still traces (`FrameRenderer.waitUntilIdle`).
                renderer.waitUntilIdle()
                try await movie.write(renderer: renderer, scene: scene) { done in
                    if DockProgress.step(Double(done) / Double(movie.frameCount))
                        != DockProgress.step(Double(export.framesDone) / Double(movie.frameCount)) {
                        DockProgress.show(Double(done) / Double(movie.frameCount))
                    }
                    export.framesDone = done
                }
            } catch is CancellationError {
                outcome = .cancelled
            } catch {
                outcome = .failed(String(describing: error))
            }
            DockProgress.show(nil)
            export.outcome = outcome
            for action in export.whenEnded { action() }
            export.whenEnded = []
        }
        return export
    }

    /// Stops the movie after the frame being drawn; nothing is kept (`Movie.write`).
    func cancel() {
        task?.cancel()
    }

    /// Runs `action` once the movie has ended, at once if it has.
    func whenEnded(_ action: @escaping @MainActor () -> Void) {
        if isWriting { whenEnded.append(action) } else { action() }
    }

    /// Seconds still to go, from the frames done so far; nil before the first is done.
    var secondsLeft: Double? {
        guard framesDone > 0 else { return nil }
        return Date().timeIntervalSince(started) / Double(framesDone) * Double(movie.frameCount - framesDone)
    }

    /// The control channel's `video status` reply.
    var status: String {
        switch outcome {
        case nil: "writing \(framesDone)/\(movie.frameCount) frames to \(movie.picture.output)"
        case .finished: "finished \(movie.picture.output)"
        case .cancelled: "cancelled \(movie.picture.output): nothing kept"
        case .failed(let message): "failed \(movie.picture.output): \(message)"
        }
    }
}

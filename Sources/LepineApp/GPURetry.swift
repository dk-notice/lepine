import Foundation
import Renderer

/// A still or video frame that fails on the GPU is drawn again, up to twice: the safety net for
/// the GPU hangs (`docs/bugs.md`), which strike now and then whatever their cause, and leave a
/// picture blank or wrong. Only `RendererError.gpuFailed` is retried; any other error is the
/// caller's. The renderer itself doesn't retry, so its tests still see every failure.
enum GPURetry {
    /// Tries after the first.
    static let retries = 2

    /// `draw`'s picture; after a GPU failure, `settle` (waiting for the queue to empty, so the
    /// next try doesn't start beside what is left of the failed one), then `draw` again.
    static func draw(settle: () -> Void, _ draw: () throws -> OffscreenImage) throws -> OffscreenImage {
        var tries = 0
        while true {
            do {
                return try draw()
            } catch RendererError.gpuFailed(let reason) where tries < retries {
                tries += 1
                NSLog("Lepine: a picture failed on the GPU (%@); drawing it again (%ld of %ld)", reason, tries, retries)
                settle()
            }
        }
    }
}

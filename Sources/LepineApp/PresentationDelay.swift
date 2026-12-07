import Foundation
import Synchronization

/// How long after the display link's target a frame actually reaches the screen (step 11a). The
/// link's target is the next refresh, but a window's frame waits behind the frames already queued
/// and the window server's compositing: measured at 25 ms (3 refreshes) at 120 fps in a window on
/// an M4 Max, steady to within 0.01 ms, and 0 at 30 fps. Each frame is posed for target + delay,
/// so the watch shows the time at which the frame is seen.
///
/// The delay is learned from Metal's presented handlers as frames go by, smoothed so one odd frame
/// doesn't move the next pose. It only shifts what time is drawn, never when frames are shown, so
/// learning it can't feed back on itself.
struct PresentationDelay {
    /// The current estimate, in seconds; 0 until a frame has been seen on screen.
    private(set) var seconds = 0.0
    private var hasSample = false

    /// How much of each new measurement is taken in: about the last 10 frames count.
    static let smoothing = 0.1
    /// Longer delays are taken as a stall (a window covered, a hitch), not the steady queue.
    static let largest = 0.1

    /// Notes a frame meant for `target` and shown at `presented` (media-clock seconds; 0 if
    /// it was never shown, which tells nothing).
    mutating func record(target: Double, presented: Double) {
        guard presented > 0 else { return }
        let delay = presented - target
        guard delay >= 0, delay <= Self.largest else { return }
        if hasSample {
            seconds += (delay - seconds) * Self.smoothing
        } else {
            seconds = delay
            hasSample = true
        }
    }

    /// Forgets the estimate: the next frame seen sets it afresh.
    mutating func reset() {
        self = PresentationDelay()
    }
}

/// A `PresentationDelay` that Metal's presented handlers (any thread) feed and the draw loop
/// (main thread) reads.
final class PresentationDelayMailbox: Sendable {
    private let delay = Mutex(PresentationDelay())

    func record(target: Double, presented: Double) {
        delay.withLock { $0.record(target: target, presented: presented) }
    }

    var seconds: Double { delay.withLock { $0.seconds } }

    func reset() {
        delay.withLock { $0.reset() }
    }
}

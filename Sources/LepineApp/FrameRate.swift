import Foundation

/// Performance → Frame Rate (step 11a): how many frames a second the window draws, at most. 120 by
/// default; 60 and 30 draw fewer frames for less power. A display that refreshes more slowly
/// than the choice limits it (an ordinary 60 Hz screen draws 60 at the 120 setting).
///
/// With Performance → Ray Tracing Paths → Fill the GPU (the default, step 12b), fewer frames leave room
/// for more paths a pixel in each, so each frame is less grainy but the GPU works as hard; with
/// One a Frame, fewer frames save power. Goals agreed with the owner, 2026-12-06:
/// `docs/features/performance.md`, "Decisions".
enum FrameRate: Int, CaseIterable {
    case fps120 = 120, fps60 = 60, fps30 = 30

    static let defaultRate = FrameRate.fps120

    /// The seconds between frames at this rate.
    var interval: Double { 1 / Double(rawValue) }
}

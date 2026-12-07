import Foundation

/// View → Frame Rate (step 11a): how many frames a second the window draws, at most. 120 by
/// default; 60 and 30 draw fewer frames for less power. A display that refreshes more slowly
/// than the choice limits it (an ordinary 60 Hz screen draws 60 at the 120 setting).
///
/// Fewer frames don't make each frame look better: the ray-traced grain settles with samples a
/// second, and each frame traces the same number either way (goals agreed with the owner,
/// 2026-12-06: `docs/plan.md`, batch v1.1).
enum FrameRate: Int, CaseIterable {
    case fps120 = 120, fps60 = 60, fps30 = 30

    static let defaultRate = FrameRate.fps120

    /// The seconds between frames at this rate.
    var interval: Double { 1 / Double(rawValue) }
}

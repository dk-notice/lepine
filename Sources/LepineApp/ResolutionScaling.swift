import Foundation
import Renderer

/// Performance → Resolution Scaling (step 14a): whether a ray-traced window frame (with the
/// accumulation) is traced smaller than the window and enlarged by MetalFX's temporal scaler.
/// Image quality comes first (owner, 2026-12-07): Dynamic, the default, scales only when the
/// chosen frame rate falls well short, not to win a few frames a second; 50% and 33% always
/// scale, for comparing or a slow Mac.
enum ResolutionScaling: String, CaseIterable {
    /// Every pixel traced, as before step 14a.
    case off
    /// Full size unless the frame rate falls well short (`ResolutionBudget`).
    case dynamic
    /// Always half the width and height (a quarter of the pixels).
    case half = "50"
    /// Always a third: the most MetalFX enlarges.
    case third = "33"

    static let defaultChoice = ResolutionScaling.dynamic

    /// The share of the width and height traced, for the fixed choices; nil for Dynamic.
    var fixedScale: Double? {
        switch self {
        case .off: 1
        case .dynamic: nil
        case .half: 0.5
        case .third: 1.0 / 3
        }
    }
}

/// Finds the size Dynamic traces at (step 14a), from each frame's GPU time and the frames drawn,
/// against the chosen frame rate. Plain values in, a scale out, so it can be tested without a
/// window, like `PathBudget`, whose rules it follows where it can.
///
/// At full size it scales only when frames drawn fall under `shortfall` of the chosen rate
/// (owner, 2026-12-07: "I don't want image scaling kicking in just to get 8 fps more"), with the
/// GPU busy (so a slow CPU or a hidden window doesn't shrink the picture), and only once
/// Performance → Ray Tracing Paths is down to one path: paths go first. It then jumps to the size the
/// frame rate predicts (pixels in proportion to the frames that fit), no smaller than
/// `smallest`. Scaled, it steps down while frames run long and back up a step at a time while
/// the GPU has room, measuring at each size rather than predicting, because macOS slows the GPU's
/// clock when it has time to spare (`PathBudget` says more). Back at full size it stays there
/// unless the rate falls well short again.
///
/// Each change restarts the accumulation and makes a new MetalFX scaler, so it judges a whole
/// second of frames and a size that ran long isn't tried again for 30 s. When even half size
/// can't hold the rate, it tries full size again every 30 s or so. A gap in the frames (the
/// window not drawing) starts the judging again rather than counting as slow frames.
struct ResolutionBudget {
    /// The sizes it traces at, as shares of the window's width and height: a tenth apart, from
    /// full size down to half (owner, 2026-12-07: never below half in Dynamic).
    static let scales: [Double] = [1, 0.9, 0.8, 0.7, 0.6, 0.5]
    static var smallest: Double { scales.last! }
    /// Frames drawn under this share of the chosen rate count as falling well short (owner,
    /// 2026-12-07): at 120 fps, under 90.
    static let shortfall = 0.75
    /// The GPU counts as the cause only when it is this busy (`PathBudget.full`).
    static let busy = PathBudget.full
    /// When jumping down, the share of the time between frames aimed for.
    static let aim = 0.85
    static let settleTime = PathBudget.settleTime
    static let period = 1.0
    static let ceilingHold = PathBudget.ceilingHold

    /// The share of the width and height the next frame traces.
    private(set) var scale = 1.0
    private var conditions: (interval: Double, width: Int, height: Int)?
    private var changed = -Double.infinity
    /// When `update` last ran: a gap of more than `pause` seconds means the window stopped
    /// drawing (display asleep, window hidden), which mustn't count as slow frames. Half a second:
    /// longer than any frame a GPU this slow would draw (half size at 2 fps).
    private var lastUpdate: Double?
    static let pause = 0.5
    /// The period being gathered: when it started, its frames drawn and their GPU times.
    private var periodStart: Double?
    private var frames = 0
    private var gpuTimes: [Double] = []
    /// A scale that ran long (or, for full size, fell well short), kept out of reach until the time given.
    private var ceiling: (scale: Double, until: Double)?

    /// Back to full size, as for a new rate or window size, or a frame that doesn't ray-trace.
    mutating func restart() {
        self = ResolutionBudget()
    }

    /// Notes one frame's GPU timing, arriving at `time` (seconds, any steady clock).
    mutating func record(_ timing: FrameTiming, at time: Double) {
        guard periodStart != nil, time - changed >= Self.settleTime else { return }
        gpuTimes.append(timing.gpuTime)
    }

    /// The scale for the next frame, drawn at `time` with `interval` seconds between frames
    /// into a drawable of `width` × `height` pixels, while Performance → Ray Tracing Paths has the
    /// count at `paths`.
    mutating func update(at time: Double, interval: Double, width: Int, height: Int, paths: Int) -> Double {
        if let conditions, abs(interval / conditions.interval - 1) > 0.1
            || conditions.width != width || conditions.height != height {
            restart()
        }
        if conditions == nil {
            conditions = (interval, width, height)
            changed = time
        }
        if let ceiling, time >= ceiling.until { self.ceiling = nil }
        defer { lastUpdate = time }
        if let lastUpdate, time - lastUpdate > Self.pause {
            // The window stopped drawing for a while: start the period again from here.
            periodStart = nil
            frames = 0
            gpuTimes.removeAll(keepingCapacity: true)
        }
        guard time - changed >= Self.settleTime else { return scale }
        guard let periodStart else {
            periodStart = time
            return scale
        }
        frames += 1
        let elapsed = time - periodStart
        guard elapsed >= Self.period, !gpuTimes.isEmpty else { return scale }
        let busy = gpuTimes.reduce(0, +) / Double(gpuTimes.count) / interval
        let long = gpuTimes.count { $0 > interval }
        let rate = Double(frames) / elapsed * interval  // frames drawn, as a share of the chosen rate
        if scale == 1 {
            if paths == 1, rate < Self.shortfall, busy > Self.busy {
                // Pixels in proportion to the frames that fit, with some room.
                let wanted = (rate * Self.aim).squareRoot()
                let next = Self.scales.first { $0 <= wanted } ?? Self.smallest
                change(to: next, ceiling: (1, time + Self.ceilingHold), at: time)
                return scale
            }
        } else if busy > PathBudget.full || long >= PathBudget.longFrames {
            if let smaller = Self.scales.first(where: { $0 < scale - 1e-9 }) {
                change(to: smaller, ceiling: (scale, time + Self.ceilingHold), at: time)
                return scale
            }
            // Even the smallest size doesn't hold the rate: scaling isn't buying what it costs
            // (MetalFX's enlarging is paid at the window's size), so once full size's hold is
            // over, try it again; it comes back down if it still falls well short. Without this,
            // a picture shrunk under a passing load could stay small for good (step 14a review).
            if ceiling == nil {
                change(to: 1, ceiling: nil, at: time)
                return scale
            }
        } else if busy < PathBudget.roomy, let larger = Self.scales.last(where: { $0 > scale + 1e-9 }),
                  larger < (ceiling?.scale ?? .infinity) - 1e-9 {
            change(to: larger, ceiling: ceiling, at: time)
            return scale
        }
        self.periodStart = time
        frames = 0
        gpuTimes.removeAll(keepingCapacity: true)
        return scale
    }

    private mutating func change(to newScale: Double, ceiling newCeiling: (scale: Double, until: Double)?, at time: Double) {
        scale = newScale
        ceiling = newCeiling
        changed = time
        periodStart = nil
        frames = 0
        gpuTimes.removeAll(keepingCapacity: true)
    }
}

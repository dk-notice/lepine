import Renderer
import Testing
@testable import LepineApp

/// How the window finds the ray-traced paths a pixel that fit in a frame (step 12b): fed made-up
/// GPU times, as a running window would see them.
@Suite struct PathBudgetTests {
    /// A pretend GPU: each frame takes `base` plus `perPath` for each path, in seconds.
    struct GPU {
        var base: Double
        var perPath: Double
        var failsAt: Double? = nil
        /// Every this many frames, one takes this many seconds longer.
        var spike: (every: Int, extra: Double)? = nil
    }

    /// Runs `seconds` of frames at `rate` a second from `start`, each timed on `gpu` and reported
    /// a frame late, as Metal's handlers report them. Returns the paths each frame traced.
    @discardableResult
    static func run(_ budget: inout PathBudget, gpu: GPU, rate: Double = 60, seconds: Double,
                    start: Double = 0, width: Int = 4112, height: Int = 2580) -> [Int] {
        var traced: [Int] = []
        var late: FrameTiming?
        let frames = Int(seconds * rate)
        for frame in 0..<frames {
            let time = start + Double(frame) / rate
            if let late { budget.record(late, at: time) }
            let paths = budget.update(at: time, interval: 1 / rate, width: width, height: height)
            traced.append(paths)
            let fails = gpu.failsAt.map { abs(time - $0) < 0.5 / rate } ?? false
            let extra = gpu.spike.map { frame % $0.every == 0 ? $0.extra : 0 } ?? 0
            late = FrameTiming(gpuTime: gpu.base + gpu.perPath * Double(paths) + extra, failed: fails)
        }
        return traced
    }

    @Test func startsAtOnePath() {
        var budget = PathBudget()
        #expect(budget.update(at: 0, interval: 1.0 / 60, width: 100, height: 100) == 1)
    }

    /// 4 ms plus 3.2 ms a path at 60 fps (16.7 ms): 3 paths take 13.6 ms (82%), between roomy and
    /// full, so it stops there; 2 take 10.4 (62%), roomy.
    @Test func addsPathsWhileThereIsRoomAndHoldsWhenNearlyFull() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.004, perPath: 0.0032), seconds: 10)
        #expect(traced.last == 3)
        #expect(traced.max() == 3)  // never tried 4, which would have run long
        #expect(traced == traced.sorted())  // only went up
    }

    /// At 120 fps one path already takes 89% of the frame (step 11b-2's 7.43 of 8.33 ms): it
    /// stays at one.
    @Test func staysAtOnePathWhenOneFillsTheFrame() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.0042, perPath: 0.0032), rate: 120, seconds: 10)
        #expect(Set(traced) == [1])
    }

    @Test func neverGoesPastTheMost() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.001, perPath: 0.0001), rate: 30, seconds: 60)
        #expect(traced.last == PathBudget.most)
        #expect(traced.max() == PathBudget.most)
    }

    /// Frames that run long lose a path each period until they fit.
    @Test func backsOffWhenFramesRunLong() {
        var budget = PathBudget()
        // Cheap: climbs to 6 in 10 s (6 paths: 14 ms, 84%).
        Self.run(&budget, gpu: GPU(base: 0.002, perPath: 0.002), seconds: 10)
        let climbed = budget.paths
        #expect(climbed >= 5)
        // The GPU gets slower (shared with another app): each path now costs 4 ms. With `climbed`
        // paths the frame runs long; it comes down until it fits (3 paths: 14 ms, 84%).
        let slower = GPU(base: 0.002, perPath: 0.004)
        let after = Self.run(&budget, gpu: slower, seconds: 10, start: 10)
        #expect(after.last == 3)
        #expect(after == after.sorted(by: >))  // only went down
    }

    /// One path apart on each side of the band: 2 paths take 66%, 3 take 94%. It finds 3 too many
    /// once, then holds at 2 for `ceilingHold` rather than going back and forth.
    @Test func doesNotSwingBetweenTwoCounts() {
        var budget = PathBudget()
        let steep = GPU(base: 0.0016, perPath: 0.0047)  // 2 paths: 11.0 ms (66%); 3: 15.7 (94%)
        let traced = Self.run(&budget, gpu: steep, seconds: 20)
        let changes = zip(traced, traced.dropFirst()).filter { $0 != $1 }.count
        #expect(traced.last == 2)
        #expect(changes == 3)  // 1 → 2 → 3 → 2, then held
    }

    /// A frame that fails on the GPU (a hang) sends it back to one path.
    @Test func dropsToOnePathAfterAFailedFrame() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.001, perPath: 0.002, failsAt: 8), seconds: 12)
        let beforeFailure = traced[Int(7.9 * 60)]
        #expect(beforeFailure > 1)
        #expect(traced[Int(8.1 * 60)] == 1)
        // And stays there for the hold: 2 isn't tried again yet.
        #expect(traced[Int(8.1 * 60)...].allSatisfy { $0 == 1 })
    }

    /// A new frame rate or window size starts again from one path: a path's cost and the frame's
    /// time both change.
    @Test func startsAgainWhenTheRateOrSizeChanges() {
        var budget = PathBudget()
        Self.run(&budget, gpu: GPU(base: 0.002, perPath: 0.002), seconds: 10)
        #expect(budget.paths > 1)
        #expect(budget.update(at: 10, interval: 1.0 / 120, width: 4112, height: 2580) == 1)
        Self.run(&budget, gpu: GPU(base: 0.002, perPath: 0.001), rate: 120, seconds: 10, start: 10)
        #expect(budget.paths > 1)
        #expect(budget.update(at: 20, interval: 1.0 / 120, width: 1280, height: 800) == 1)
    }

    /// The display link's interval wobbles by a fraction of a millisecond: not a new rate.
    @Test func aWobblingIntervalIsNotANewRate() {
        var budget = PathBudget()
        Self.run(&budget, gpu: GPU(base: 0.002, perPath: 0.002), seconds: 10)
        let paths = budget.paths
        #expect(budget.update(at: 10, interval: 1.0 / 60 + 0.0002, width: 4112, height: 2580) == paths)
    }

    /// Frames whose mean fits but of which some run past the frame's time (each misses a
    /// refresh) are too many: 3 paths take 13.6 ms (82%), yet every tenth frame takes 6 ms more,
    /// 19.6 ms, so it holds at 2, where the slow frames still fit (16.4 ms).
    @Test func backsOffWhenSomeFramesRunPastTheFrameTime() {
        var budget = PathBudget()
        let spiky = GPU(base: 0.004, perPath: 0.0032, spike: (10, 0.006))
        let traced = Self.run(&budget, gpu: spiky, seconds: 10)
        #expect(traced.last == 2)
    }

    /// At one path, frames that keep running past the frame's time (every tenth takes 19.2 ms
    /// of 16.7) don't make it climb, though the mean (43%) has room (v1.1 code review).
    @Test func staysAtOnePathWhileFramesRunLong() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.004, perPath: 0.0032, spike: (10, 0.012)), seconds: 10)
        #expect(Set(traced) == [1])
    }

    /// The hold after a failed frame outlasts a restart (here a new window size), or a resize
    /// would climb straight back to the count that hung (v1.1 code review).
    @Test func aFailedFrameHoldsThroughARestart() {
        var budget = PathBudget()
        Self.run(&budget, gpu: GPU(base: 0.001, perPath: 0.002, failsAt: 8), seconds: 9)
        let traced = Self.run(&budget, gpu: GPU(base: 0.001, perPath: 0.002), seconds: 28.9, start: 9,
                              width: 1280, height: 800)
        #expect(Set(traced) == [1])  // the hold runs to 38 s
        let after = Self.run(&budget, gpu: GPU(base: 0.001, perPath: 0.002), seconds: 5, start: 38.5,
                             width: 1280, height: 800)
        #expect(after.last! > 1)
    }

    /// One slow frame alone doesn't cost a path.
    @Test func aStraySlowFrameIsLetPass() {
        var budget = PathBudget()
        let traced = Self.run(&budget, gpu: GPU(base: 0.004, perPath: 0.0032, spike: (300, 0.006)), seconds: 10)
        #expect(traced.last == 3)
    }
}

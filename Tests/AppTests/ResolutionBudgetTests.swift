import Renderer
import Testing
@testable import LepineApp

/// How Performance → Resolution Scaling → Dynamic finds the size a ray-traced window frame is traced at
/// (step 14a): fed made-up GPU times, with frames drawn only as fast as that GPU finishes them.
@Suite struct ResolutionBudgetTests {
    /// A pretend GPU: each frame takes `fixed` (the passes at the window's size: enlarging, tone
    /// mapping) plus `traced` times the share of the pixels traced, in seconds.
    struct GPU {
        var fixed: Double
        var traced: Double
        func time(at scale: Double) -> Double { fixed + traced * scale * scale }
    }

    /// Runs `seconds` of frames at `rate` a second from `start`, each drawn once the last has
    /// finished on `gpu` (never faster than `rate`, and every `stall` frames one more interval
    /// late) and its timing reported a frame late, as Metal's handlers report them. Returns the
    /// scale each frame traced at.
    @discardableResult
    static func run(_ budget: inout ResolutionBudget, gpu: GPU, rate: Double = 60, seconds: Double,
                    start: Double = 0, paths: Int = 1, width: Int = 6144, height: Int = 3456,
                    slowCPU: Bool = false) -> [Double] {
        var scales: [Double] = []
        var late: FrameTiming?
        var time = start
        while time < start + seconds {
            if let late { budget.record(late, at: time) }
            let scale = budget.update(at: time, interval: 1 / rate, width: width, height: height, paths: paths)
            scales.append(scale)
            let gpuTime = gpu.time(at: scale)
            late = FrameTiming(gpuTime: gpuTime)
            // A slow CPU draws every other refresh, whatever the GPU takes.
            time += slowCPU ? 2 / rate : max(1 / rate, gpuTime)
        }
        return scales
    }

    @Test func startsAtFullSize() {
        var budget = ResolutionBudget()
        #expect(budget.update(at: 0, interval: 1.0 / 60, width: 100, height: 100, paths: 1) == 1)
    }

    /// The owner's M4 Max full screen at 120 fps with lamp shadows: about 9.4 ms a frame, so 106
    /// fps, 88% of the rate. Short, but not well short: it stays at full size (owner, 2026-12-07:
    /// not "just to get 8 fps more").
    @Test func staysAtFullSizeWhenTheRateIsOnlyALittleShort() {
        var budget = ResolutionBudget()
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.001, traced: 0.0084), rate: 120, seconds: 20)
        #expect(Set(scales) == [1])
    }

    /// The owner's M4 Pro with a 5K display, full screen at 60 fps: about 30 ms a frame, half
    /// the rate. It scales, settles on a size that holds 60, and never goes below half: 60%
    /// (12.7 ms, 76% of the frame; 70% would take 16.2 ms, 97%).
    @Test func scalesWhenTheRateFallsWellShortAndSettlesWhereItHolds() {
        var budget = ResolutionBudget()
        let gpu = GPU(fixed: 0.003, traced: 0.027)
        let scales = Self.run(&budget, gpu: gpu, rate: 60, seconds: 30)
        let last = scales.last!
        #expect(last == 0.6)
        #expect(scales.min()! >= ResolutionBudget.smallest)
        #expect(gpu.time(at: last) <= PathBudget.full / 60)  // holds 60 fps there
        // The size settled: the last 10 s at one scale.
        #expect(Set(scales.suffix(600)).count == 1)
    }

    /// However slow the GPU, Dynamic stops at half the width and height.
    @Test func neverGoesBelowHalf() {
        var budget = ResolutionBudget()
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.01, traced: 0.1), rate: 60, seconds: 20)
        #expect(scales.last == ResolutionBudget.smallest)
        #expect(scales.min() == ResolutionBudget.smallest)
    }

    /// Paths go first: while Performance → Ray Tracing Paths traces more than one, it doesn't scale.
    @Test func doesNotScaleWhilePathsCanStillGo() {
        var budget = ResolutionBudget()
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.003, traced: 0.027), seconds: 10, paths: 2)
        #expect(Set(scales) == [1])
    }

    /// Frames that come slowly for a reason other than the GPU (here the CPU draws every other
    /// refresh, the GPU half idle) don't shrink the picture.
    @Test func doesNotScaleWhenTheGPUIsNotTheCause() {
        var budget = ResolutionBudget()
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.002, traced: 0.004), seconds: 10, slowCPU: true)
        #expect(Set(scales) == [1])
    }

    /// Once the GPU has room again (another app stopped using it), it climbs back a step at a
    /// time to full size, after the 30 s hold on full size.
    @Test func climbsBackToFullSizeWhenTheGPUHasRoom() {
        var budget = ResolutionBudget()
        let slow = Self.run(&budget, gpu: GPU(fixed: 0.003, traced: 0.027), seconds: 10)
        #expect(slow.last! < 1)
        let fast = Self.run(&budget, gpu: GPU(fixed: 0.001, traced: 0.008), seconds: 60, start: 10)
        #expect(fast.last == 1)
        #expect(fast == fast.sorted())  // only went up
    }

    /// Where full size falls just under the line and a step down has room, it doesn't swing
    /// back and forth: full size is held off for 30 s each time.
    @Test func doesNotSwingBetweenSizes() {
        var budget = ResolutionBudget()
        // Full size: 23 ms at 60 fps, 72% of the rate; 90%: 18.8 ms, still long; 80%: 14.9.
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.001, traced: 0.022), seconds: 120)
        let changes = zip(scales, scales.dropFirst()).count { $0 != $1 }
        #expect(changes <= 8, "\(changes) changes in 120 s")
    }

    /// A new frame rate or window size starts again from full size.
    @Test func startsAgainForANewRateOrSize() {
        var budget = ResolutionBudget()
        let scales = Self.run(&budget, gpu: GPU(fixed: 0.003, traced: 0.027), seconds: 10)
        #expect(scales.last! < 1)
        #expect(budget.update(at: 10, interval: 1.0 / 60, width: 3000, height: 2000, paths: 1) == 1)
        Self.run(&budget, gpu: GPU(fixed: 0.003, traced: 0.027), seconds: 10, start: 11)
        #expect(budget.update(at: 21, interval: 1.0 / 30, width: 6144, height: 3456, paths: 1) == 1)
    }

    /// A pause in drawing (the display asleep for 10 s) on a GPU that already misses refreshes at
    /// full size (88% of the rate, busy) doesn't count as slow frames.
    @Test func aPauseInDrawingDoesNotShrinkThePicture() {
        var budget = ResolutionBudget()
        let gpu = GPU(fixed: 0.001, traced: 0.0084)
        Self.run(&budget, gpu: gpu, rate: 120, seconds: 1.7)
        let after = Self.run(&budget, gpu: gpu, rate: 120, seconds: 10, start: 11.7)
        #expect(Set(after) == [1])
    }

    /// When even half size can't hold the rate (MetalFX's enlarging is paid at the window's size,
    /// so it costs much more than its share of the pixels), it goes back to full size once the
    /// hold is over, where the rate is still above the line, and stays there.
    @Test func goesBackToFullSizeWhenHalfSizeDoesNotHoldEither() {
        var budget = ResolutionBudget()
        // Under a passing load full size falls well short; afterwards it gets 90.5% of 120 fps
        // (9.2 ms), while half size takes 9.0 ms, still over the frame.
        let loaded = Self.run(&budget, gpu: GPU(fixed: 0.008, traced: 0.012), rate: 120, seconds: 10)
        #expect(loaded.last! < 1)
        let after = Self.run(&budget, gpu: GPU(fixed: 0.0084, traced: 0.0008), rate: 120, seconds: 60, start: 10)
        #expect(after.last == 1)
        #expect(Set(after.suffix(1200)) == [1])  // the last 10 s at full size
    }

    @Test func fixedChoicesScaleByTheirShare() {
        #expect(ResolutionScaling.off.fixedScale == 1)
        #expect(ResolutionScaling.dynamic.fixedScale == nil)
        #expect(ResolutionScaling.half.fixedScale == 0.5)
        #expect(ResolutionScaling.third.fixedScale == 1.0 / 3)
    }
}

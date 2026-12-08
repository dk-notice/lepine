import Foundation
import Testing
@testable import LepineApp

/// The Mac's readings in the statistics overlay (step 14a-3): IOReport's GPU power and clock, the
/// GPU's busy share, the app's CPU, and how they are shown when macOS gives none.
@Suite struct MacReadingsTests {
    /// IOReport labels each energy channel's unit; the GPU's is nanojoules on an M4 Max.
    @Test func energyBecomesWattsInEachUnit() {
        #expect(PowerReport.watts(energy: 2_000_000_000, unit: "nJ", seconds: 0.5) == 4)
        #expect(PowerReport.watts(energy: 2_000, unit: "mJ", seconds: 0.5) == 4)
        #expect(PowerReport.watts(energy: 2_000_000, unit: "uJ", seconds: 0.5) == 4)
        #expect(PowerReport.watts(energy: 2, unit: "J", seconds: 0.5) == 4)
        #expect(PowerReport.watts(energy: 2, unit: "events", seconds: 0.5) == nil)
        #expect(PowerReport.watts(energy: 2, unit: nil, seconds: 0.5) == nil)
        #expect(PowerReport.watts(energy: 2, unit: "nJ", seconds: 0) == nil)
    }

    /// The clock is the mean over the time the GPU worked: time switched off doesn't pull it
    /// down.
    @Test func clockIsWeightedByTimeInEachActiveState() throws {
        let frequencies = [0.0, 338, 1578]
        let mean = try #require(PowerReport.meanClock(residencies: [1_000_000, 1, 3], frequencies: frequencies))
        #expect(abs(mean - (338 + 3 * 1578) / 4) < 1e-9)
        #expect(PowerReport.meanClock(residencies: [5, 0, 0], frequencies: frequencies) == nil)  // never active
        #expect(PowerReport.meanClock(residencies: [1, 1], frequencies: frequencies) == nil)     // table doesn't match
    }

    /// `voltage-states9` holds (hertz, voltage) pairs; the frequencies are every other number.
    @Test func frequencyTableReadsEveryOtherNumberAsHertz() {
        var data = Data()
        for value: UInt32 in [0, 0, 338_000_000, 600_000, 1_578_000_000, 950_000] {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        #expect(PowerReport.frequencies(fromVoltageStates: data) == [0, 338, 1578])
    }

    @Test func cpuShareIsCPUTimeOverWallTime() {
        #expect(MacReadings.share(cpuSeconds: 0.75, over: 0.5) == 1.5)  // one and a half cores
        #expect(MacReadings.share(cpuSeconds: 0.1, over: 0) == nil)
    }

    /// Each reading shows on its own; one macOS won't give shows "–" and the rest stay.
    @Test func overlayShowsADashForAMissingReading() {
        let full = MacReadings.Reading(gpuBusy: 0.97, gpuMHz: 1578, gpuWatts: 42.34, gpuMemory: 1_300_000_000,
                                       appCPU: 0.14)
        #expect(StatisticsOverlay.gpuLine(full) == "GPU 97% busy, 1578 MHz, 42.3 W")
        #expect(StatisticsOverlay.memoryLine(full) == "GPU memory 1.21 GB, app CPU 14%")
        let partial = MacReadings.Reading(gpuBusy: 0.5, gpuMemory: 300 << 20)
        #expect(StatisticsOverlay.gpuLine(partial) == "GPU 50% busy, – MHz, – W")
        #expect(StatisticsOverlay.memoryLine(partial) == "GPU memory 300 MB, app CPU –")
        #expect(StatisticsOverlay.readingsFields(partial) == ["gpu-busy 50", "gpu-memory-mb 300"])
    }

    /// On this Mac (M3 or later, macOS 27) IOReport and IOKit give every reading without `sudo`.
    /// Fails if a macOS update moves them, which is when the overlay starts showing "–".
    @Test func thisMacGivesEveryReading() async throws {
        let power = try #require(PowerReport(), "IOReport couldn't be opened")
        #expect(power.frequencies.count > 1 && power.frequencies.max()! > 300, "no GPU frequency table")
        #expect(power.sample(at: ProcessInfo.processInfo.systemUptime) == nil)  // the first only starts
        // Keep the GPU's clock state counted: some active time is needed for a clock.
        try await Task.sleep(for: .milliseconds(300))
        let sample = try #require(power.sample(at: ProcessInfo.processInfo.systemUptime))
        let watts = try #require(sample.gpuWatts, "no GPU Energy channel")
        #expect(watts >= 0 && watts < 200)
        if let clock = sample.gpuMHz { #expect(clock > 100 && clock < 5000) }
        let busy = try #require(MacReadings.gpuBusy(), "no Device Utilization % from IOAccelerator")
        #expect(busy >= 0 && busy <= 1)
    }
}

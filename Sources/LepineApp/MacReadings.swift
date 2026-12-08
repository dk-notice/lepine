import Foundation
import IOKit
import Synchronization

/// What the Mac reports about the GPU and the app, for the statistics overlay and the control
/// channel's `stats` (step 14a-3), none needing `sudo`. Each reading is nil when macOS won't give
/// it, and the overlay shows "–".
///
/// One for the whole app, since every window shares the GPU. Taking a reading costs about 4 ms
/// (IOReport's sample), so it is taken on a queue of its own, not in a frame: the window asks for
/// one each time its statistics period ends (`refresh()`) and shows the latest that has arrived:
/// the watts, clock and CPU are means over the period before (0.5 to 1 s ago), the busy share
/// is the driver's value when that reading was taken.
final class MacReadings: Sendable {
    struct Reading: Equatable {
        /// The GPU's share of time busy, 0 to 1 (IOKit's `IOAccelerator`, "Device Utilization %":
        /// the whole GPU's, not only this app's).
        var gpuBusy: Double?
        /// The GPU's mean clock while active, in MHz, and its mean power in watts (IOReport).
        var gpuMHz: Double?
        var gpuWatts: Double?
        /// The GPU memory this app holds, in bytes (Metal's `currentAllocatedSize`): set by the
        /// window, which has the device.
        var gpuMemory: Int?
        /// This app's CPU time over the interval, as a share of one core (1 = one core's worth,
        /// as Activity Monitor shows it: more than 1 when several threads run).
        var appCPU: Double?
    }

    static let shared = MacReadings()

    private let queue = DispatchQueue(label: "Lepine.MacReadings", qos: .utility)
    private let state = Mutex<State>(State())

    private struct State {
        var latest = Reading()
        var lastRequest: Double?
    }

    /// Only touched on `queue`.
    private nonisolated(unsafe) var power: PowerReport??
    private nonisolated(unsafe) var lastCPU: (cpuSeconds: Double, time: Double)?

    /// The latest reading, without the GPU memory (the window adds its own).
    var latest: Reading { state.withLock { $0.latest } }

    /// Asks for a new reading. Several windows make one reading a period between them, not one
    /// each over a shorter, noisier span.
    func refresh() {
        let now = ProcessInfo.processInfo.systemUptime
        let asked = state.withLock { state in
            if let last = state.lastRequest, now - last < 0.45 { return false }
            // After a gap (statistics hidden a while) the last reading is stale: show none.
            if let last = state.lastRequest, now - last > Self.longestInterval { state.latest = Reading() }
            state.lastRequest = now
            return true
        }
        guard asked else { return }
        queue.async { [self] in
            let reading = takeReading()
            state.withLock { $0.latest = reading }
        }
    }

    /// The longest interval a reading averages over. After a longer gap (statistics hidden, the
    /// window not drawing) the first reading would be the gap's mean, so it is left out.
    static let longestInterval = 2.0

    /// Runs on `queue`.
    private func takeReading() -> Reading {
        let now = ProcessInfo.processInfo.systemUptime
        if power == nil { power = .some(PowerReport()) }
        let gpu = power??.sample(at: now)
        let cpuSeconds = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1e9
        defer { lastCPU = (cpuSeconds, now) }
        return Reading(gpuBusy: Self.gpuBusy(), gpuMHz: gpu?.gpuMHz, gpuWatts: gpu?.gpuWatts,
                       appCPU: lastCPU.flatMap { Self.share(cpuSeconds: cpuSeconds - $0.cpuSeconds,
                                                            over: now - $0.time) })
    }

    /// CPU seconds as a share of one core over `seconds` of wall time.
    static func share(cpuSeconds: Double, over seconds: Double) -> Double? {
        seconds > 0 && seconds <= longestInterval && cpuSeconds >= 0 ? cpuSeconds / seconds : nil
    }

    /// The GPU's busy share from its driver's statistics (Apple silicon has one GPU).
    static func gpuBusy() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let statistics = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString,
                                                         kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
        return (statistics?["Device Utilization %"] as? NSNumber).map { $0.doubleValue / 100 }
    }
}

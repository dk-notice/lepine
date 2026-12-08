import Foundation
import IOKit

/// The GPU's power and clock, read through IOReport: the counters `powermetrics` reads, but
/// without `sudo` (step 14a-3). IOReport is Apple's but private (`/usr/lib/libIOReport.dylib`, no
/// header), so it is opened at run time: if a macOS update removes a function or renames a
/// channel, `init` or `sample()` returns nil and the overlay shows "–" instead of failing.
///
/// Channel names and the frequency table's place follow macmon (Rust, MIT,
/// github.com/vladkens/macmon, `src/sources.rs`), checked on an M4 Max with macOS 27.0: "Energy
/// Model" / "GPU Energy" counts nanojoules, "GPU Stats" / "GPU Performance States" / "GPUPH"
/// gives the time spent in each of the GPU's clock states (OFF, P1 … P15), and the `pmgr`
/// device's `voltage-states9` lists each state's frequency. The CPU's energy channels read 0
/// on macOS 27 without an Apple entitlement, so there are no CPU watts (owner, 2026-12-07).
///
/// Not thread-safe: `MacReadings` calls it from one queue.
final class PowerReport {
    /// The GPU over one interval between samples.
    struct Sample: Equatable {
        /// Mean power in watts; nil if the energy channel wasn't found.
        var gpuWatts: Double?
        /// Mean clock while active, in MHz; nil if the GPU was never active or the states and the
        /// frequency table don't match.
        var gpuMHz: Double?
    }

    private let library: IOReportLibrary
    private let subscription: OpaquePointer
    private let channels: CFMutableDictionary
    /// Each clock state's frequency in MHz, state 0 (OFF) first; empty if not found.
    let frequencies: [Double]
    private var last: (sample: CFDictionary, time: Double)?

    /// Nil if IOReport can't be opened or subscribed to.
    init?() {
        guard let library = IOReportLibrary() else { return nil }
        guard let energy = library.copyChannelsInGroup("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue(),
              let states = library.copyChannelsInGroup("GPU Stats" as CFString, "GPU Performance States" as CFString,
                                                       0, 0, 0)?.takeRetainedValue()
        else { return nil }
        library.mergeChannels(energy, states, nil)
        var subscribed: Unmanaged<CFMutableDictionary>?
        guard let subscription = library.createSubscription(nil, energy, &subscribed, 0, nil),
              let channels = subscribed?.takeRetainedValue()
        else { return nil }
        self.library = library
        self.subscription = subscription
        self.channels = channels
        frequencies = Self.readFrequencyTable()
    }

    /// The GPU's power and clock since the last call (at `time`, seconds on a steady clock); nil
    /// on the first call, or if IOReport gave no sample.
    func sample(at time: Double) -> Sample? {
        guard let now = library.createSamples(subscription, channels, nil)?.takeRetainedValue() else { return nil }
        defer { last = (now, time) }
        // After a long gap the first sample would be the gap's mean, not the last period's.
        guard let last, time > last.time, time - last.time <= MacReadings.longestInterval,
              let delta = library.createSamplesDelta(last.sample, now, nil)?.takeRetainedValue(),
              let list = (delta as NSDictionary)["IOReportChannels"] as? [CFDictionary]
        else { return nil }
        var result = Sample()
        for channel in list {
            let name = library.string(library.channelName, channel)
            if name == "GPU Energy", library.string(library.group, channel) == "Energy Model" {
                result.gpuWatts = Self.watts(energy: library.integerValue(channel, 0),
                                             unit: library.string(library.unitLabel, channel), seconds: time - last.time)
            } else if name == "GPUPH" {
                let states = (0..<library.stateCount(channel)).map {
                    (name: library.stateName(channel, $0)?.takeUnretainedValue() as String? ?? "",
                     residency: library.stateResidency(channel, $0))
                }
                result.gpuMHz = Self.meanClock(states: states, frequencies: frequencies)
            }
        }
        return result
    }

    /// Mean power from an energy counter's change: IOReport labels each channel's unit.
    static func watts(energy: Int64, unit: String?, seconds: Double) -> Double? {
        let joules: Double
        switch unit {
        case "J": joules = 1
        case "mJ": joules = 1e-3
        case "uJ": joules = 1e-6
        case "nJ": joules = 1e-9
        default: return nil
        }
        guard seconds > 0 else { return nil }
        return Double(energy) * joules / seconds
    }

    /// The mean clock while the GPU worked: each active state's frequency weighted by the time
    /// spent in it. As macmon does, the states that aren't running (OFF, IDLE, DOWN: OFF alone on
    /// the M4 Max) are left out, and the active ones are matched in order to the table's non-zero
    /// frequencies; nil if they don't match one to one.
    static func meanClock(states: [(name: String, residency: Int64)], frequencies: [Double]) -> Double? {
        let active = states.filter { !["OFF", "IDLE", "DOWN"].contains($0.name.uppercased()) }
        let clocks = frequencies.filter { $0 > 0 }
        guard !active.isEmpty, active.count == clocks.count else { return nil }
        let total = active.reduce(Int64(0)) { $0 + $1.residency }
        guard total > 0 else { return nil }
        let weighted = zip(active, clocks).reduce(0.0) { $0 + Double($1.0.residency) * $1.1 }
        return weighted / Double(total)
    }

    /// The frequencies in `voltage-states9`, in MHz: pairs of 32-bit little-endian numbers,
    /// frequency in hertz then voltage (on the M4 Max: 0, 338 … 1578 MHz, the top matching
    /// `powermetrics`).
    static func frequencies(fromVoltageStates data: Data) -> [Double] {
        stride(from: 0, to: data.count - 7, by: 8).map { offset in
            let hertz = data.subdata(in: offset..<offset + 4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            return Double(UInt32(littleEndian: hertz)) / 1e6
        }
    }

    private static func readFrequencyTable() -> [Double] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleARMIODevice"),
                                           &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            var name = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(entry, &name) == KERN_SUCCESS,
                  String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) == "pmgr",
                  let data = IORegistryEntryCreateCFProperty(entry, "voltage-states9" as CFString,
                                                             kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data
            else { continue }
            return frequencies(fromVoltageStates: data)
        }
        return []
    }
}

/// IOReport's functions, looked up by name at run time (it has no public header). Each type is
/// the C function's signature as macmon and other readers declare it.
private struct IOReportLibrary {
    typealias CopyChannelsInGroup = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64)
        -> Unmanaged<CFMutableDictionary>?
    typealias MergeChannels = @convention(c) (CFMutableDictionary, CFMutableDictionary, CFTypeRef?) -> Void
    typealias CreateSubscription = @convention(c) (UnsafeRawPointer?, CFMutableDictionary,
                                                   UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64,
                                                   CFTypeRef?) -> OpaquePointer?
    typealias CreateSamples = @convention(c) (OpaquePointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    typealias CreateSamplesDelta = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    typealias ChannelString = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    typealias IntegerValue = @convention(c) (CFDictionary, Int32) -> Int64
    typealias StateCount = @convention(c) (CFDictionary) -> Int32
    typealias StateResidency = @convention(c) (CFDictionary, Int32) -> Int64
    typealias StateName = @convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?

    let copyChannelsInGroup: CopyChannelsInGroup
    let mergeChannels: MergeChannels
    let createSubscription: CreateSubscription
    let createSamples: CreateSamples
    let createSamplesDelta: CreateSamplesDelta
    let group: ChannelString
    let channelName: ChannelString
    let unitLabel: ChannelString
    let integerValue: IntegerValue
    let stateCount: StateCount
    let stateResidency: StateResidency
    let stateName: StateName

    init?() {
        // In the system's shared cache rather than on disk, which dlopen finds by this path.
        guard let handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else { return nil }
        func function<T>(_ name: String, _ type: T.Type) -> T? {
            dlsym(handle, name).map { unsafeBitCast($0, to: type) }
        }
        guard let copyChannelsInGroup = function("IOReportCopyChannelsInGroup", CopyChannelsInGroup.self),
              let mergeChannels = function("IOReportMergeChannels", MergeChannels.self),
              let createSubscription = function("IOReportCreateSubscription", CreateSubscription.self),
              let createSamples = function("IOReportCreateSamples", CreateSamples.self),
              let createSamplesDelta = function("IOReportCreateSamplesDelta", CreateSamplesDelta.self),
              let group = function("IOReportChannelGetGroup", ChannelString.self),
              let channelName = function("IOReportChannelGetChannelName", ChannelString.self),
              let unitLabel = function("IOReportChannelGetUnitLabel", ChannelString.self),
              let integerValue = function("IOReportSimpleGetIntegerValue", IntegerValue.self),
              let stateCount = function("IOReportStateGetCount", StateCount.self),
              let stateResidency = function("IOReportStateGetResidency", StateResidency.self),
              let stateName = function("IOReportStateGetNameForIndex", StateName.self)
        else { return nil }
        self.copyChannelsInGroup = copyChannelsInGroup
        self.mergeChannels = mergeChannels
        self.createSubscription = createSubscription
        self.createSamples = createSamples
        self.createSamplesDelta = createSamplesDelta
        self.group = group
        self.channelName = channelName
        self.unitLabel = unitLabel
        self.integerValue = integerValue
        self.stateCount = stateCount
        self.stateResidency = stateResidency
        self.stateName = stateName
    }

    /// A channel's group, name or unit (the "Get" functions don't hand over ownership).
    func string(_ get: ChannelString, _ channel: CFDictionary) -> String? {
        get(channel)?.takeUnretainedValue() as String?
    }
}

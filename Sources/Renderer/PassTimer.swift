import Foundation
import Metal

/// The named GPU passes of a frame, in the order a frame runs them. Each encoder is labeled with
/// its pass's `label` (what Xcode's and Instruments' GPU traces show); the control channel shows
/// the `rawValue`.
public enum GPUPass: String, CaseIterable, Sendable {
    case instances
    case occlusionDepths = "occlusion-depths"
    case occlusion
    case studioLight = "studio-light"
    case surfaces
    case rayTracing = "ray-tracing"
    case accumulation
    case antialiasing
    case depthOfField = "depth-of-field"
    case toneMapping = "tone-mapping"
    case capture

    var label: String {
        switch self {
        case .instances: "Instance acceleration structure"
        case .occlusionDepths: "Ambient occlusion depths"
        case .occlusion: "Ambient occlusion"
        case .studioLight: "Studio light"
        case .surfaces: "Surfaces (G-buffer)"
        case .rayTracing: "Ray tracing"
        case .accumulation: "Accumulation"
        case .antialiasing: "Temporal antialiasing"
        case .depthOfField: "Depth of field"
        case .toneMapping: "Tone mapping"
        case .capture: "Screenshot copy"
        }
    }
}

/// How long the GPU spent on one window frame: in all (`gpuTime`) and on each named pass.
public struct FrameTiming: Sendable, Equatable {
    /// Each command buffer's start to end, added up (`FrameRenderer.gpuTime(of:)`), in seconds.
    public var gpuTime: Double
    /// Each pass's own time, from the GPU's timestamp counters, in seconds; a pass run more than
    /// once in the frame is added up. Empty when the counters weren't sampled. MetalFX's denoiser
    /// encodes its own work and isn't timed: it shows only in `gpuTime`.
    public var passes: [GPUPass: Double]

    public init(gpuTime: Double, passes: [GPUPass: Double] = [:]) {
        self.gpuTime = gpuTime
        self.passes = passes
    }

    /// Each pass's mean time a frame over the frames that ran it.
    public static func meanPasses(of timings: [FrameTiming]) -> [GPUPass: Double] {
        var sums: [GPUPass: (total: Double, frames: Int)] = [:]
        for timing in timings {
            for (pass, seconds) in timing.passes {
                sums[pass, default: (0, 0)].total += seconds
                sums[pass, default: (0, 0)].frames += 1
            }
        }
        return sums.mapValues { $0.total / Double($0.frames) }
    }
}

/// Times each named pass of a window frame from the GPU's own timestamp counters (step 11b):
/// real busy time a pass, which step 12b sizes its work from.
///
/// Apple GPUs sample timestamps only at stage boundaries, the start and end of an encoder
/// (`MTLCounterSamplingPoint.atStageBoundary`; probed on an M4 Max: draw and dispatch boundaries
/// are not supported), so a pass is one encoder. Its samples go into a counter sample buffer
/// through the pass descriptor's `sampleBufferAttachments`, read back once the frame is done.
///
/// A render pass is timed as its vertex stage plus its fragment stage, each start to end, not
/// from the vertex stage's start to the fragment stage's end: the vertex stage starts as soon
/// as the pass is scheduled, often alongside earlier work, while the fragment stage waits for
/// the images it reads. Timed start to end, the tone-mapping pass took 6.7 ms of a 6.8 ms frame
/// (full screen, ray-traced); timed by stage, 0.25 ms (step 11b, M4 Max). A stage that overlaps
/// other work on the GPU still counts the overlap.
///
/// Unchecked Sendable: Metal's objects aren't marked Sendable, but the device and counter set
/// are only read after `init`, and sample buffers pass from frame to frame under a lock.
final class PassTimer: @unchecked Sendable {
    /// Two samples a pass, and room for a ray-traced frame at many samples a pixel (a batch a
    /// pass) plus every other pass.
    static let samplesPerFrame = 64

    private let device: MTLDevice
    private let counterSet: MTLCounterSet
    /// Sample buffers whose frames are done, ready for the next frame (one per frame in flight),
    /// under `lock`: frames take them on the main thread and give them back on Metal's.
    private let lock = NSLock()
    private var free: [MTLCounterSampleBuffer] = []
    /// A CPU and a GPU timestamp taken together when the timer was made, to turn GPU ticks into
    /// nanoseconds. On an M4 Max both clocks run in nanoseconds, but Metal doesn't promise it.
    private let calibration: (cpu: MTLTimestamp, gpu: MTLTimestamp)

    /// Nil on a GPU that can't sample timestamps at stage boundaries.
    init?(device: MTLDevice) {
        guard device.supportsCounterSampling(.atStageBoundary),
              let set = device.counterSets?.first(where: { $0.name == MTLCommonCounterSet.timestamp.rawValue })
        else { return nil }
        self.device = device
        counterSet = set
        calibration = device.sampleTimestamps()
    }

    /// A recording for one frame; nil if no sample buffer could be made.
    func begin() -> PassTimestamps? {
        let buffer = lock.withLock { free.popLast() } ?? {
            let descriptor = MTLCounterSampleBufferDescriptor()
            descriptor.counterSet = counterSet
            descriptor.sampleCount = Self.samplesPerFrame
            descriptor.storageMode = .shared
            descriptor.label = "Pass timestamps"
            return try? device.makeCounterSampleBuffer(descriptor: descriptor)
        }()
        guard let buffer else { return nil }
        return PassTimestamps(buffer: buffer)
    }

    /// Hands the sample buffer back unread, for a frame that failed before it was committed.
    func recycle(_ timestamps: PassTimestamps) {
        lock.withLock { free.append(timestamps.buffer) }
    }

    /// Each pass's time once the frame's command buffers have all completed; hands the sample
    /// buffer back for another frame.
    func finish(_ timestamps: PassTimestamps) -> [GPUPass: Double] {
        defer { recycle(timestamps) }
        let count = timestamps.intervals.count * 2
        guard count > 0, let data = try? timestamps.buffer.resolveCounterRange(0..<count) else { return [:] }
        let ticks = data.withUnsafeBytes { Array($0.bindMemory(to: MTLCounterResultTimestamp.self)) }
        guard ticks.count >= count else { return [:] }
        let now = device.sampleTimestamps()
        let gpuSpan = Double(now.gpu &- calibration.gpu)
        let nanosecondsPerTick = gpuSpan > 0 ? Double(now.cpu &- calibration.cpu) / gpuSpan : 1
        var times: [GPUPass: Double] = [:]
        for (i, pass) in timestamps.intervals.enumerated() {
            let start = ticks[2 * i].timestamp, end = ticks[2 * i + 1].timestamp
            // A sample the GPU couldn't take reads as MTLCounterErrorValue.
            guard start != MTLCounterErrorValue, end != MTLCounterErrorValue, end >= start else { continue }
            times[pass, default: 0] += Double(end - start) * nanosecondsPerTick * 1e-9
        }
        return times
    }
}

/// One frame's pass timestamps while it is being encoded: which pass each pair of samples (an
/// interval) belongs to. Encoders made through the `MTLCommandBuffer` methods below take the next
/// pair, a render pass two.
final class PassTimestamps {
    let buffer: MTLCounterSampleBuffer
    /// The pass each interval belongs to: interval i is samples 2i and 2i + 1.
    private(set) var intervals: [GPUPass] = []

    init(buffer: MTLCounterSampleBuffer) {
        self.buffer = buffer
    }

    /// The sample indices for the next interval, or nil when the buffer is full (the pass then
    /// goes untimed).
    fileprivate func next(_ pass: GPUPass) -> (start: Int, end: Int)? {
        guard hasRoom(for: 1) else { return nil }
        intervals.append(pass)
        return (intervals.count * 2 - 2, intervals.count * 2 - 1)
    }

    fileprivate func hasRoom(for count: Int) -> Bool {
        (intervals.count + count) * 2 <= PassTimer.samplesPerFrame
    }
}

extension MTLCommandBuffer {
    /// A compute encoder labeled for `pass`, timed if `timing` is given.
    func makeComputeCommandEncoder(_ pass: GPUPass, timing: PassTimestamps?) -> MTLComputeCommandEncoder? {
        let encoder: MTLComputeCommandEncoder?
        if let timing, let (start, end) = timing.next(pass) {
            let descriptor = MTLComputePassDescriptor()
            let attachment = descriptor.sampleBufferAttachments[0]!
            attachment.sampleBuffer = timing.buffer
            attachment.startOfEncoderSampleIndex = start
            attachment.endOfEncoderSampleIndex = end
            encoder = makeComputeCommandEncoder(descriptor: descriptor)
        } else {
            encoder = makeComputeCommandEncoder()
        }
        encoder?.label = pass.label
        return encoder
    }

    /// A render encoder for `descriptor`, labeled for `pass` and timed (its vertex stage and its
    /// fragment stage, added up: `PassTimer`) if `timing` is given. Changes the descriptor's
    /// sample attachment.
    func makeRenderCommandEncoder(_ pass: GPUPass, descriptor: MTLRenderPassDescriptor,
                                  timing: PassTimestamps?) -> MTLRenderCommandEncoder? {
        let attachment = descriptor.sampleBufferAttachments[0]!
        if let timing, timing.hasRoom(for: 2), let vertex = timing.next(pass), let fragment = timing.next(pass) {
            attachment.sampleBuffer = timing.buffer
            attachment.startOfVertexSampleIndex = vertex.start
            attachment.endOfVertexSampleIndex = vertex.end
            attachment.startOfFragmentSampleIndex = fragment.start
            attachment.endOfFragmentSampleIndex = fragment.end
        } else {
            attachment.sampleBuffer = nil
        }
        let encoder = makeRenderCommandEncoder(descriptor: descriptor)
        encoder?.label = pass.label
        return encoder
    }

    /// An acceleration-structure encoder labeled for `pass`, timed if `timing` is given.
    func makeAccelerationStructureCommandEncoder(_ pass: GPUPass,
                                                 timing: PassTimestamps?) -> MTLAccelerationStructureCommandEncoder? {
        let encoder: MTLAccelerationStructureCommandEncoder?
        if let timing, let (start, end) = timing.next(pass) {
            let descriptor = MTLAccelerationStructurePassDescriptor()
            let attachment = descriptor.sampleBufferAttachments[0]!
            attachment.sampleBuffer = timing.buffer
            attachment.startOfEncoderSampleIndex = start
            attachment.endOfEncoderSampleIndex = end
            encoder = makeAccelerationStructureCommandEncoder(descriptor: descriptor)
        } else {
            encoder = makeAccelerationStructureCommandEncoder()
        }
        encoder?.label = pass.label
        return encoder
    }

    /// A blit encoder labeled for `pass`, timed if `timing` is given.
    func makeBlitCommandEncoder(_ pass: GPUPass, timing: PassTimestamps?) -> MTLBlitCommandEncoder? {
        let encoder: MTLBlitCommandEncoder?
        if let timing, let (start, end) = timing.next(pass) {
            let descriptor = MTLBlitPassDescriptor()
            let attachment = descriptor.sampleBufferAttachments[0]!
            attachment.sampleBuffer = timing.buffer
            attachment.startOfEncoderSampleIndex = start
            attachment.endOfEncoderSampleIndex = end
            encoder = makeBlitCommandEncoder(descriptor: descriptor)
        } else {
            encoder = makeBlitCommandEncoder()
        }
        encoder?.label = pass.label
        return encoder
    }
}

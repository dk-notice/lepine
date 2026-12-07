import Foundation
import Metal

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
/// are only read after `init`, and the sample buffers and calibration change only under a lock.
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
    /// A CPU and a GPU timestamp taken together, to turn GPU ticks into nanoseconds (under
    /// `lock`). On an M4 Max both clocks run in nanoseconds, but Metal doesn't promise it. Taken
    /// again if either clock seems to have gone back (a counter reset, say).
    private var calibration: (cpu: MTLTimestamp, gpu: MTLTimestamp)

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

    /// Hands the sample buffer back for another frame.
    private func recycle(_ timestamps: PassTimestamps) {
        lock.withLock { free.append(timestamps.buffer) }
    }

    /// The GPU clock's rate from the calibration to now; 1 (both in nanoseconds, as measured)
    /// until enough time has passed to tell, or after a clock went back.
    private func nanosecondsPerTick() -> Double {
        let now = device.sampleTimestamps()
        return lock.withLock {
            guard now.gpu > calibration.gpu, now.cpu > calibration.cpu else {
                calibration = now
                return 1
            }
            let gpuSpan = Double(now.gpu - calibration.gpu)
            return gpuSpan > 1e7 ? Double(now.cpu - calibration.cpu) / gpuSpan : 1
        }
    }

    /// Each pass's time once the frame's command buffers have all completed; hands the sample
    /// buffer back for another frame.
    func finish(_ timestamps: PassTimestamps) -> [GPUPass: Double] {
        defer { recycle(timestamps) }
        let count = timestamps.intervals.count * 2
        guard count > 0, let data = try? timestamps.buffer.resolveCounterRange(0..<count) else { return [:] }
        let ticks = data.withUnsafeBytes { Array($0.bindMemory(to: MTLCounterResultTimestamp.self)) }
        guard ticks.count >= count else { return [:] }
        let nanosecondsPerTick = nanosecondsPerTick()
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

import Foundation
import Metal

/// What went wrong when a command buffer failed on the GPU, in words: the kind of failure and the
/// passes it reached. Made for the GPU hangs (`docs/bugs.md`): a bare "Caused GPU Hang Error"
/// doesn't say whether the instance build, the surface pass, the tracing or the tone mapping
/// was running.
///
/// Metal reports each encoder's state only when the command buffer asks for it
/// (`MTLCommandBufferErrorOption.encoderExecutionStatus`, set by `makeReportingCommandBuffer`);
/// encoders are found by their labels, which every pass sets (`GPUPass.label`).
enum GPUFailure {
    /// "hang; faulted: Ray tracing; affected: Tone mapping", or the error's own text when Metal
    /// gave no encoder states.
    static func describe(_ error: Error) -> String {
        let error = error as NSError
        var parts = [kind(of: error)]
        if let infos = error.userInfo[MTLCommandBufferEncoderInfoErrorKey] as? [MTLCommandBufferEncoderInfo] {
            for state in [MTLCommandEncoderErrorState.faulted, .affected, .pending, .unknown] {
                let labels = infos.filter { $0.errorState == state }.map { $0.label.isEmpty ? "unlabeled" : $0.label }
                if !labels.isEmpty { parts.append("\(name(of: state)): \(labels.joined(separator: ", "))") }
            }
        }
        return parts.joined(separator: "; ")
    }

    /// The failure's kind, by Metal's code, with its own words for anything else.
    private static func kind(of error: NSError) -> String {
        guard error.domain == MTLCommandBufferErrorDomain,
              let raw = UInt(exactly: error.code), let code = MTLCommandBufferError.Code(rawValue: raw) else {
            return error.localizedDescription
        }
        switch code {
        case .timeout: return "timeout"
        case .pageFault: return "page fault (a read outside memory the GPU may use)"
        case .accessRevoked: return "access revoked (the system stopped this app's GPU work)"
        case .notPermitted: return "not permitted"
        case .outOfMemory: return "out of memory"
        case .invalidResource: return "invalid resource (one was freed or purged)"
        case .memoryless: return "memoryless image too large"
        case .stackOverflow: return "stack overflow"
        default: return "\(error.localizedDescription) (code \(error.code))"
        }
    }

    private static func name(of state: MTLCommandEncoderErrorState) -> String {
        switch state {
        case .faulted: "faulted"
        case .affected: "affected"
        case .pending: "not started"
        case .completed: "completed"
        default: "unknown"
        }
    }
}

extension MTLCommandQueue {
    /// A command buffer that, if it fails, says which of its encoders faulted and which it took
    /// with it (`GPUFailure`). Every command buffer the renderer makes comes from here.
    func makeReportingCommandBuffer() -> MTLCommandBuffer? {
        let descriptor = MTLCommandBufferDescriptor()
        descriptor.errorOptions = .encoderExecutionStatus
        return makeCommandBuffer(descriptor: descriptor)
    }
}

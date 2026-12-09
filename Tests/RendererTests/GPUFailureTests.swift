import Foundation
import Metal
import Testing
@testable import Renderer

/// A failed command buffer's error in words (`GPUFailure`), for the GPU hangs (`docs/bugs.md`).
@Suite struct GPUFailureTests {
    @Test func metalsCodesAreNamed() {
        let fault = NSError(domain: MTLCommandBufferErrorDomain, code: Int(MTLCommandBufferError.Code.pageFault.rawValue))
        #expect(GPUFailure.describe(fault).hasPrefix("page fault"))
        let timeout = NSError(domain: MTLCommandBufferErrorDomain, code: Int(MTLCommandBufferError.Code.timeout.rawValue))
        #expect(GPUFailure.describe(timeout) == "timeout")
    }

    @Test func anotherErrorKeepsItsOwnWords() {
        let other = NSError(domain: "elsewhere", code: 7, userInfo: [NSLocalizedDescriptionKey: "it broke"])
        #expect(GPUFailure.describe(other) == "it broke")
    }

    /// The renderer's command buffers ask Metal for each encoder's state, without which a
    /// failure can't name its pass.
    @Test func commandBuffersReportTheirEncoders() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(device.makeCommandQueue())
        let commandBuffer = try #require(queue.makeReportingCommandBuffer())
        #expect(commandBuffer.errorOptions.contains(.encoderExecutionStatus))
    }
}

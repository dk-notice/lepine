import Foundation
import Testing
@testable import LepineApp
import Renderer

/// A picture that fails on the GPU is drawn again, up to twice (`GPURetry`). The GPU can't be
/// made to fail on purpose, so a stand-in drawing throws Metal's failure.
@Suite struct GPURetryTests {
    static let picture = OffscreenImage(width: 1, height: 1, bgraBytes: [0, 0, 0, 255])

    /// A drawing that fails on the GPU its first `failures` times, counting its tries and settles.
    final class Drawing {
        var failures: Int
        var tries = 0, settles = 0
        init(failing failures: Int) { self.failures = failures }
        func draw() throws -> OffscreenImage {
            tries += 1
            if tries <= failures { throw RendererError.gpuFailed("hang") }
            return GPURetryTests.picture
        }
    }

    @Test func aFailedPictureIsDrawnAgain() throws {
        let drawing = Drawing(failing: 2)
        let image = try GPURetry.draw(settle: { drawing.settles += 1 }, drawing.draw)
        #expect(image.bgraBytes == Self.picture.bgraBytes)
        #expect(drawing.tries == 3)
        #expect(drawing.settles == 2, "the queue empties before each new try")
    }

    @Test func aThirdFailureIsTheCallers() {
        let drawing = Drawing(failing: 3)
        #expect(throws: RendererError.self) { try GPURetry.draw(settle: {}, drawing.draw) }
        #expect(drawing.tries == 3)
    }

    @Test func otherErrorsAreNotRetried() {
        var tries = 0
        #expect(throws: RendererError.self) {
            try GPURetry.draw(settle: {}) { tries += 1; throw RendererError.setupFailed("texture") }
        }
        #expect(tries == 1)
    }
}

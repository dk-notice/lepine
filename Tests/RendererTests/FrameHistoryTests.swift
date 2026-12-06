import Testing
import simd
@testable import Renderer

/// A window's last frame is used only for the same list of meshes: one part swapped for another
/// at the same place in the list would otherwise inherit its motion. No GPU needed.
@Suite struct FrameHistoryTests {
    private let size = SIMD2(64, 48)
    private let meshes = [MeshHandle(index: 0), MeshHandle(index: 1)]

    private func historyAfterOneFrame() -> FrameHistory {
        let history = FrameHistory()
        history.record(viewProjection: matrix_identity_float4x4,
                       transforms: [matrix_identity_float4x4, matrix_identity_float4x4], meshes: meshes,
                       size: size, lighting: .studio, antialiased: true)
        return history
    }

    @Test func theSameMeshesFindTheLastFrame() {
        #expect(historyAfterOneFrame().previousFrame(size: size, meshes: meshes, lighting: .studio,
                                                     antialiased: true) != nil)
    }

    @Test func aMeshSwappedAtTheSameCountStartsAgain() {
        let swapped = [MeshHandle(index: 0), MeshHandle(index: 2)]
        #expect(historyAfterOneFrame().previousFrame(size: size, meshes: swapped, lighting: .studio,
                                                     antialiased: true) == nil)
    }

    @Test func aMeshAddedStartsAgain() {
        #expect(historyAfterOneFrame().previousFrame(size: size, meshes: meshes + [MeshHandle(index: 2)],
                                                     lighting: .studio, antialiased: true) == nil)
    }
}

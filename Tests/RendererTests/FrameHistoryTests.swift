import Testing
import simd
@testable import Renderer

/// A window's history is used only while last frame drew the same things in the same order
/// (step 12-1): the item identities, not just their count, must match.
@Suite struct FrameHistoryTests {
    private func history(recording identities: [Int]) -> FrameHistory {
        let history = FrameHistory()
        history.record(viewProjection: matrix_identity_float4x4,
                       transforms: identities.map { _ in matrix_identity_float4x4 }, meshes: identities,
                       materials: identities.map { _ in .dielectric([0.5, 0.5, 0.5], roughness: 1) }, lightTurn: 0,
                       identities: identities,
                       size: [64, 48], lighting: .studio, antialiased: true)
        return history
    }

    private func previous(_ history: FrameHistory, _ identities: [Int]) -> Bool {
        history.previousFrame(size: [64, 48], identities: identities, lighting: .studio, antialiased: true) != nil
    }

    @Test func theSameItemsKeepTheHistory() {
        #expect(previous(history(recording: [0, 1, 2]), [0, 1, 2]))
    }

    @Test func aReorderedListOfTheSameLengthStartsAfresh() {
        #expect(!previous(history(recording: [0, 1, 2]), [0, 2, 1]))
    }

    @Test func anItemSwappedForAnotherStartsAfresh() {
        #expect(!previous(history(recording: [0, 1, 2]), [0, 1, 3]))
    }

    /// Switching Lighting → Ray Tracing between Shadows and Shadows and Reflections, or Lamp Shadows,
    /// changes the light every pixel holds, so the history starts again (step 13a).
    @Test func aChangeOfLightingEffectsStartsAfresh() {
        let history = history(recording: [0, 1, 2])
        #expect(history.previousFrame(size: [64, 48], identities: [0, 1, 2], lighting: .studio, antialiased: true,
                                      effects: .all) != nil)
        #expect(history.previousFrame(size: [64, 48], identities: [0, 1, 2], lighting: .studio, antialiased: true,
                                      effects: LightingEffects(lampShadows: false)) == nil)
        #expect(history.previousFrame(size: [64, 48], identities: [0, 1, 2], lighting: .studio, antialiased: true,
                                      effects: LightingEffects(reflections: false)) == nil)
    }
}

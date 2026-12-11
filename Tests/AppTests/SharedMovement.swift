import Renderer
@testable import LepineApp

/// One renderer and one movement scene (every part's mesh, uploaded) for all the App suites that
/// draw the whole movement: building them takes over a second, and nothing changes them once
/// built (`MovementScene.scene(at:)` only reads its meshes). What a test changes stays its own:
/// its `FrameHistory`, camera and options. Sharing across suites relies on tests running one at a
/// time (`scripts/test.sh` passes `--no-parallel`): a suite's `.serialized` orders only its own.
@MainActor enum SharedMovement {
    /// Built on first use; a failure to build fails each test that asks for it.
    static let shared = Result {
        let renderer = try FrameRenderer()
        return (renderer: renderer, scene: try MovementScene(renderer: renderer))
    }
}

import simd

/// What to draw in one frame: a camera and a list of meshes, each placed by a transform with a
/// material. Built fresh for every frame by the app; the meshes themselves are uploaded once
/// (`FrameRenderer.upload`).
public struct RenderScene {
    public var camera: Camera
    public var items: [DrawItem]
    /// Radians the studio is turned about +Z, the movement's axis, on top of its set turn: the
    /// moving light (step 15). 0 is the studio as it has always stood.
    public var lightTurn: Float

    public init(camera: Camera, items: [DrawItem], lightTurn: Float = 0) {
        self.camera = camera
        self.items = items
        self.lightTurn = lightTurn
    }
}

public struct DrawItem {
    public var mesh: MeshHandle
    /// Part frame to world: rotation and translation only (the shader turns normals with it).
    public var transform: simd_float4x4
    public var material: Material
    /// Which thing this is, the same from frame to frame even when its mesh changes (the
    /// hairspring swaps between prebuilt shapes as the balance swings), so a window's history
    /// (`FrameHistory`) knows last frame's list showed the same things in the same order. Unique
    /// within a scene; a scene that never changes its list can leave it 0 (step 12-1).
    public var identity: Int

    public init(mesh: MeshHandle, transform: simd_float4x4, material: Material, identity: Int = 0) {
        self.mesh = mesh
        self.transform = transform
        self.material = material
        self.identity = identity
    }
}

/// A mesh uploaded to the GPU, by its position in the renderer's list.
public struct MeshHandle: Hashable, Sendable {
    let index: Int
}

import simd

/// What to draw in one frame: a camera and a list of meshes, each placed by a transform with a
/// material. Built fresh for every frame by the app; the meshes themselves are uploaded once
/// (`FrameRenderer.upload`).
public struct RenderScene {
    public var camera: Camera
    public var items: [DrawItem]

    public init(camera: Camera, items: [DrawItem]) {
        self.camera = camera
        self.items = items
    }
}

public struct DrawItem {
    public var mesh: MeshHandle
    /// Part frame to world: rotation and translation only (the shader turns normals with it).
    public var transform: simd_float4x4
    public var material: Material

    public init(mesh: MeshHandle, transform: simd_float4x4, material: Material) {
        self.mesh = mesh
        self.transform = transform
        self.material = material
    }
}

/// A mesh uploaded to the GPU, by its position in the renderer's list.
public struct MeshHandle: Hashable, Sendable {
    let index: Int
}

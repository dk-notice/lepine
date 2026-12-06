import Geometry
import Metal

/// A mesh's vertices and triangle indices in GPU buffers, uploaded once and never changed.
struct GPUMesh {
    let vertices: MTLBuffer
    let indices: MTLBuffer
    let indexCount: Int
    /// Bytes from one vertex to the next: position and normal, three floats each.
    static let vertexStride = 24

    /// Interleaves position and normal per vertex as six floats, the layout of `MeshVertex` in
    /// MeshShading.h (packed_float3 twice, 24 bytes).
    init(_ mesh: Mesh, device: MTLDevice) throws {
        var interleaved: [Float] = []
        interleaved.reserveCapacity(mesh.positions.count * 6)
        for (p, n) in zip(mesh.positions, mesh.normals) {
            interleaved += [p.x, p.y, p.z, n.x, n.y, n.z]
        }
        guard !mesh.indices.isEmpty,
              let vertices = device.makeBuffer(bytes: interleaved, length: interleaved.count * 4),
              let indices = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4)
        else { throw RendererError.setupFailed("mesh buffers") }
        self.vertices = vertices
        self.indices = indices
        self.indexCount = mesh.indices.count
    }
}

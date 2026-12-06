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
    ///
    /// Refuses a mesh that would draw wrongly without any error: a normal missing for a vertex
    /// (the zip below would drop the vertex), an index past the last vertex (the GPU would read
    /// past the buffer), or a stray index that makes no whole triangle.
    init(_ mesh: Mesh, device: MTLDevice) throws {
        guard mesh.positions.count == mesh.normals.count else {
            throw RendererError.setupFailed("mesh has \(mesh.positions.count) positions but \(mesh.normals.count) normals")
        }
        guard mesh.indices.count % 3 == 0, mesh.indices.allSatisfy({ Int($0) < mesh.positions.count }) else {
            throw RendererError.setupFailed("mesh indices don't make whole triangles of its \(mesh.positions.count) vertices")
        }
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

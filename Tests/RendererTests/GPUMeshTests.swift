import Geometry
import Metal
import Testing
@testable import Renderer

/// Uploading refuses a mesh that would otherwise draw wrongly without an error.
@Suite struct GPUMeshTests {
    private let triangle = Mesh(positions: [[0, 0, 0], [1, 0, 0], [0, 1, 0]],
                                normals: [[0, 0, 1], [0, 0, 1], [0, 0, 1]], indices: [0, 1, 2])

    private func device() throws -> MTLDevice {
        try #require(MTLCreateSystemDefaultDevice())
    }

    @Test func aWholeTriangleUploads() throws {
        let mesh = try GPUMesh(triangle, device: device())
        #expect(mesh.indexCount == 3)
        #expect(mesh.vertices.length == 3 * GPUMesh.vertexStride)
    }

    @Test func aMissingNormalIsRefused() throws {
        var mesh = triangle
        mesh.normals.removeLast()
        #expect(throws: RendererError.self) { try GPUMesh(mesh, device: device()) }
    }

    @Test func anIndexPastTheLastVertexIsRefused() throws {
        var mesh = triangle
        mesh.indices[2] = 3
        #expect(throws: RendererError.self) { try GPUMesh(mesh, device: device()) }
    }

    @Test func aStrayIndexIsRefused() throws {
        var mesh = triangle
        mesh.indices.append(0)
        #expect(throws: RendererError.self) { try GPUMesh(mesh, device: device()) }
    }
}

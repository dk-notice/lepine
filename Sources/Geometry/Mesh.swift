/// A triangle mesh, ready to hand to the renderer: one position and one normal per vertex, three
/// indices per triangle, counterclockwise seen from outside. Millimeters, in the part's own frame.
///
/// A vertex on a sharp edge appears once per face that meets there, each copy with that face's
/// normal; on a smooth curve the copies are shared. So "is it closed" is a question about
/// positions, not indices (see GeometryTests).
public struct Mesh: Sendable {
    public var positions: [SIMD3<Float>] = []
    public var normals: [SIMD3<Float>] = []
    public var indices: [UInt32] = []

    public init() {}

    public init(positions: [SIMD3<Float>], normals: [SIMD3<Float>], indices: [UInt32]) {
        self.positions = positions
        self.normals = normals
        self.indices = indices
    }

    public var triangleCount: Int { indices.count / 3 }

    /// Adds a vertex and returns its index.
    mutating func addVertex(_ position: SIMD3<Float>, normal: SIMD3<Float>) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        return UInt32(positions.count - 1)
    }

    mutating func addTriangle(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        indices += [a, b, c]
    }

    /// Adds another mesh's triangles alongside this one's, as one mesh.
    mutating func append(_ other: Mesh) {
        let offset = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        indices += other.indices.map { $0 + offset }
    }
}

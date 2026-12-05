import simd
@testable import Geometry

/// Checks any mesh test can make: closed, well formed, and how much it holds.
enum MeshChecks {
    /// Every edge, with corners matched by position (a sharp edge's vertex is stored once per
    /// face), and how many times each is used in each direction. A closed, consistently wound
    /// mesh uses every edge exactly once each way.
    static func edgeProblems(_ mesh: Mesh) -> [String] {
        var ids: [SIMD3<Int32>: Int] = [:]
        func id(_ index: UInt32) -> Int {
            let p = mesh.positions[Int(index)]
            let key = SIMD3<Int32>((p * 100_000).rounded(.toNearestOrEven))  // 10 nm grid
            if let existing = ids[key] { return existing }
            ids[key] = ids.count
            return ids.count - 1
        }
        var directed: [SIMD2<Int>: Int] = [:]
        for t in 0..<mesh.triangleCount {
            let c = (0..<3).map { id(mesh.indices[3 * t + $0]) }
            for k in 0..<3 { directed[SIMD2(c[k], c[(k + 1) % 3]), default: 0] += 1 }
        }
        var problems: [String] = []
        for (edge, count) in directed {
            let reverse = directed[SIMD2(edge.y, edge.x)] ?? 0
            if count != 1 || reverse != 1 { problems.append("edge \(edge): \(count) one way, \(reverse) the other") }
        }
        return problems
    }

    static func triangleArea(_ mesh: Mesh, _ t: Int) -> Float {
        let (a, b, c) = corners(mesh, t)
        return simd_length(simd_cross(b - a, c - a)) / 2
    }

    /// Volume enclosed, by the divergence theorem: positive when the triangles face outwards.
    static func volume(_ mesh: Mesh) -> Double {
        (0..<mesh.triangleCount).reduce(0.0) { sum, t in
            let (a, b, c) = corners(mesh, t)
            return sum + Double(simd_dot(a, simd_cross(b, c))) / 6
        }
    }

    static func corners(_ mesh: Mesh, _ t: Int) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) {
        (mesh.positions[Int(mesh.indices[3 * t])], mesh.positions[Int(mesh.indices[3 * t + 1])],
         mesh.positions[Int(mesh.indices[3 * t + 2])])
    }
}

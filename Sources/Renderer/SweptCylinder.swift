import simd

/// The space a moving part can be in while it turns: the cylinder round its own Z axis that
/// holds its mesh (step 14b-2). A window frame's paths that cross one may see it move, so the
/// accumulation keeps those pixels to a short history (`TemporalAccumulation.longFrames` says
/// why the rest may average longer).
///
/// Items turning about the same axis (the parts on one arbor, the hand on its wheel) share one
/// cylinder spanning all their heights, so a ray tests each arbor once.
///
/// It holds only for parts that turn about their own Z axis, as every moving part of a calibre
/// does (`Placement`): a part that slid or tilted would leave its cylinder. The App's
/// `MovementSceneTests.movingPartsOnlyTurnAboutTheirOwnAxes` guards that.
///
/// Twin of `SweptCylinder` in RayTracing.metal.
struct SweptCylinder: Equatable {
    /// A point on the axis, the axis (a unit vector), and the cylinder's radius and extent along
    /// the axis from that point.
    var base: SIMD3<Float>
    var radius: Float
    var axis: SIMD3<Float>
    var start: Float
    var end: Float

    /// The cylinders of the items whose transform or mesh changed since last frame (the
    /// hairspring keeps its transform but swaps shapes), one per axis. Empty for a first frame.
    static func moving(_ items: [DrawItem], meshes: [GPUMesh], previousTransforms: [simd_float4x4]?,
                       previousMeshes: [Int]?) -> [SweptCylinder] {
        guard let previousTransforms, let previousMeshes, previousTransforms.count == items.count,
              previousMeshes.count == items.count else { return [] }
        var cylinders: [SweptCylinder] = []
        for (i, item) in items.enumerated()
        where item.transform != previousTransforms[i] || item.mesh.index != previousMeshes[i] {
            let mesh = meshes[item.mesh.index]
            let t = item.transform
            let axis = normalize(SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z))
            let origin = SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
            // One already on this axis: the same direction, and this origin on its line
            // (0.001 mm: parts on one arbor sit exactly on it, in single precision).
            if let k = cylinders.firstIndex(where: { c in
                dot(c.axis, axis) > 0.99999 && length(cross(origin - c.base, c.axis)) < 0.001
            }) {
                let along = dot(origin - cylinders[k].base, cylinders[k].axis)
                cylinders[k].radius = max(cylinders[k].radius, mesh.axialRadius)
                cylinders[k].start = min(cylinders[k].start, along + mesh.axialHeights.lowerBound)
                cylinders[k].end = max(cylinders[k].end, along + mesh.axialHeights.upperBound)
            } else {
                cylinders.append(SweptCylinder(base: origin, radius: mesh.axialRadius, axis: axis,
                                               start: mesh.axialHeights.lowerBound, end: mesh.axialHeights.upperBound))
            }
        }
        return cylinders
    }
}

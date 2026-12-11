import Movement

/// The mesh of a plate or bridge (`FramePart`), in the plate's frame (it doesn't move): each slab's
/// region traced into outlines (`RegionContour`) and extruded between the slab's heights. Each
/// slab is a closed solid of its own; where two meet, their faces lie inside the part, never seen
/// on metal. A turned part (a jewel) is spun from its cross-section instead (`TurnedShape`): one
/// closed surface, since clear ruby would show faces inside it.
public enum FramePartShape {
    public static func mesh(for part: FramePart) -> Mesh {
        if let turning = part.turning { return TurnedShape.mesh(for: turning) }
        var mesh = Mesh()
        for slab in part.slabs { mesh.append(self.mesh(for: slab)) }
        return mesh
    }

    /// One slab on its own: a closed solid (or several, if its region falls into pieces).
    static func mesh(for slab: FramePart.Slab) -> Mesh {
        mesh(of: RegionContour.outlines(of: slab.region), for: slab)
    }

    /// The slab's mesh from its region's outlines, already traced. Tracing is the slow part, so
    /// the tests trace each slab once and build its mesh from that (`FrameClearanceTests`).
    static func mesh(of outlines: [Outline], for slab: FramePart.Slab) -> Mesh {
        var mesh = Mesh()
        let middle = Float((slab.bottom + slab.top) / 2)
        for outline in outlines {
            var piece = Extrusion.mesh(of: outline, thickness: slab.top - slab.bottom)
            piece.positions = piece.positions.map { $0 + SIMD3(0, 0, middle) }
            mesh.append(piece)
        }
        return mesh
    }
}

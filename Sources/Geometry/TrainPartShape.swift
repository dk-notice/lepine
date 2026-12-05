import Movement

/// The mesh of any going-train part, in its own frame: its arbor's axis along Z, its faces at
/// ±thickness/2. Toothed parts come from `WheelShape`; round ones (arbors, the barrel drum) are
/// extruded circles.
public enum TrainPartShape {
    public static func mesh(for part: TrainPart) -> Mesh {
        switch part.shape {
        case .toothed(let spec):
            return WheelShape.mesh(for: spec)
        case .round(let radius, let holeRadius):
            let step = WheelShape.maxArcStep
            let holes = holeRadius > 0 ? [Array(Outline.circle(radius: holeRadius, maxStep: step).reversed())] : []
            return Extrusion.mesh(of: Outline(outer: Outline.circle(radius: radius, maxStep: step), holes: holes),
                                  thickness: part.thickness)
        }
    }

    /// The furthest any point of the part reaches from its axis.
    public static func outerRadius(of part: TrainPart) -> Double {
        switch part.shape {
        case .toothed(let spec): WheelShape.tipRadius(for: spec)
        case .round(let radius, _): radius
        }
    }
}

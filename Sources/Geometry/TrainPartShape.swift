import Movement

/// The mesh of any part (`TrainPart`), in its own frame: its arbor's axis along Z, its faces at
/// ±thickness/2. Toothed parts come from `WheelShape`, hands from `HandShape`; round ones
/// (arbors, pipes, the barrel drum) are extruded circles, and flat outlines (the pallet fork's
/// pieces) are extruded as given.
public enum TrainPartShape {
    public static func mesh(for part: TrainPart) -> Mesh {
        switch part.shape {
        case .toothed(let spec):
            return WheelShape.mesh(for: spec)
        case .hand(let spec):
            return HandShape.mesh(for: spec)
        case .outline(let points):
            return Extrusion.mesh(of: Outline(outer: points, holes: []), thickness: part.thickness)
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
        case .hand(let spec): max(spec.length, spec.tail.map { $0.length + $0.width / 2 } ?? 0)
        case .outline(let points): points.map { ($0 * $0).sum().squareRoot() }.max() ?? 0
        }
    }
}

/// The named GPU passes of a frame, in the order a frame runs them. Each encoder is labeled with
/// its pass's `label` (what Xcode's and Instruments' GPU traces show); the control channel shows
/// the `rawValue`.
public enum GPUPass: String, CaseIterable, Sendable {
    case instances
    case shadowMaps = "shadow-maps"
    case occlusionDepths = "occlusion-depths"
    case occlusion
    case studioLight = "studio-light"
    case surfaces
    case rayTracing = "ray-tracing"
    case accumulation
    case antialiasing
    case depthOfField = "depth-of-field"
    case toneMapping = "tone-mapping"
    case capture

    var label: String {
        switch self {
        case .instances: "Instance acceleration structure"
        case .occlusionDepths: "Ambient occlusion depths"
        case .occlusion: "Ambient occlusion"
        case .shadowMaps: "Shadow maps"
        case .studioLight: "Studio light"
        case .surfaces: "Surfaces (G-buffer)"
        case .rayTracing: "Ray tracing"
        case .accumulation: "Accumulation"
        case .antialiasing: "Temporal antialiasing"
        case .depthOfField: "Depth of field"
        case .toneMapping: "Tone mapping"
        case .capture: "Screenshot copy"
        }
    }
}

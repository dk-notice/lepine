import simd

/// Where in the pixel each pass of a supersampled still is drawn (step 7d-1): the camera is
/// shifted by a fraction of a pixel per pass, and the passes averaged (Antialiasing.metal). The
/// points are the Halton sequence in bases 2 and 3, as the window's jitter (`FrameHistory.jitter`),
/// which spreads any number of them evenly over the pixel.
enum Supersampling {
    /// Passes in a still lit without ray tracing. A ray-traced still draws one per batch of paths
    /// (`RayTracedLighting.samplesPerBatch`): 16 at the default 256 samples a pixel.
    static let stillPoints = 16

    /// The shift of pass `index` of `count`, in pixels, each axis within ±0.5. A single pass is
    /// drawn at the pixel's center, as without antialiasing.
    static func offset(_ index: Int, of count: Int) -> SIMD2<Float> {
        guard count > 1 else { return .zero }
        return SIMD2(FrameHistory.halton(index + 1, base: 2), FrameHistory.halton(index + 1, base: 3)) - 0.5
    }
}

/// Twin of `StillSampleUniforms` in Antialiasing.metal.
struct StillSampleUniforms {
    var first: UInt32
    var weight: Float
    var background: SIMD4<Float>
}

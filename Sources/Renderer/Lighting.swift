/// How a frame is lit.
public enum Lighting: Sendable, Equatable {
    /// The studio's light alone, as image-based lighting (step 7a): no part shadows or reflects
    /// another. Fast enough for every window frame.
    case studio
    /// The studio's light darkened where the image shows a point enclosed by nearby parts:
    /// screen-space ambient occlusion (step 7b-3, `ScreenSpaceOcclusion`). No ray tracing, so it
    /// costs a fraction of `live`; it can't show reflections of other parts.
    case studioWithOcclusion
    /// The studio's light traced through the movement with hardware ray tracing (step 7b-1):
    /// parts reflect each other and shadow the studio. Each pixel averages this many random
    /// paths: few give a grainy image, many a clean one.
    case rayTraced(samplesPerPixel: Int)
    /// Ray tracing for a running window (step 7b-2): `liveSamplesPerPixel` paths a pixel, a new
    /// set each frame, at the target's full resolution, cleaned up from earlier frames as
    /// `denoiser` says. Needs a `FrameHistory`, one per window, which carries what the previous
    /// frame drew.
    case live(LiveDenoiser)

    /// Enough for a clean still: at the window's 1280 × 800, the back at 256 samples differs from
    /// one at 1024 in 7 pixels by more than the reference images' tolerance (64: 235 pixels), and
    /// the whole `--render` took 1.85 s on an M4 Max against 1.74 s without ray tracing (step 7b-1).
    public static let stillSamplesPerPixel = 256

    /// Paths a pixel in each window frame.
    public static let liveSamplesPerPixel = 1
}

/// What the lighting adds to the plain studio light: Lighting → Ray Tracing (Shadows, or Shadows and
/// Reflections) and Lighting → Lamp Shadows.
public struct LightingEffects: Sendable, Equatable {
    /// Ray-traced only: parts a reflection meets are lit and seen in it; off, they only darken
    /// (Shadows) (step 13a).
    public var reflections: Bool
    /// The lamps cast shadows that fall away from them. Ray-traced: shadow rays aimed at the
    /// studio's two bright lamps (`StudioLamps`, step 13a; about 2 ms more a frame full screen on
    /// an M4 Max); off, all the studio's shadows are found as before: soft, and without the lamps'
    /// direction on metal. Studio-lit: shadow maps of the two lamps and the softbox
    /// (`ShadowMaps`, step 13b-1); off, no part casts a shadow.
    public var lampShadows: Bool
    /// Studio-lit only: the share of a shadow light's light taken away where it is blocked.
    /// 1 takes it all, as is physically right, but looked too dark; the default 0.4 leaves
    /// shadows fainter, as the owner chose (2026-12-07; cast-shadows.md, "Decisions"). From 0 to 1
    /// (the shader clamps it). The app always uses the default; tests set 1 to check the shadows'
    /// shape at full depth.
    public var shadowStrength: Float

    public init(reflections: Bool = true, lampShadows: Bool = true, shadowStrength: Float = 0.4) {
        self.reflections = reflections
        self.lampShadows = lampShadows
        self.shadowStrength = shadowStrength
    }

    /// Every effect: the default.
    public static let all = LightingEffects()
}

/// How a ray-traced window frame's grain is cleaned up (step 7b-2).
public enum LiveDenoiser: String, CaseIterable, Sendable {
    /// A running mean over the last frames of each pixel's difference from the studio-only light,
    /// followed through the motion vectors (Accumulation.metal). Open faces stay exact and sharp;
    /// shadows and reflections of other parts smooth out over a few frames. The default (owner,
    /// 2026-12-05): MetalFX's denoiser took 13 to 25 ms a frame on an M4 Max and softened the
    /// picture.
    case accumulation
    /// MetalFX's temporal denoiser at full resolution, with the camera jittered so it also
    /// smooths edges (`TemporalDenoiser`).
    case metalFX
    /// None: the grain shows, for comparison.
    case none
}

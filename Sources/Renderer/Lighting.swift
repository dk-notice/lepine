/// How a frame is lit.
public enum Lighting: Sendable, Equatable {
    /// The studio's light alone, as image-based lighting (step 7a): no part shadows or reflects
    /// another. Fast enough for every window frame.
    case studio
    /// The studio's light traced through the movement with hardware ray tracing (step 7b-1):
    /// parts reflect each other and shadow the studio. Each pixel averages this many random
    /// paths: few give a grainy image, many a clean one.
    case rayTraced(samplesPerPixel: Int)

    /// Enough for a clean still: at the window's 1280 × 800, the back at 256 samples differs from
    /// one at 1024 in 7 pixels by more than the reference images' tolerance (64: 235 pixels), and
    /// the whole `--render` took 1.85 s on an M4 Max against 1.74 s without ray tracing (step 7b-1).
    public static let stillSamplesPerPixel = 256
}

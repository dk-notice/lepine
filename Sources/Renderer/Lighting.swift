/// How a frame is lit.
public enum Lighting: Sendable, Equatable {
    /// The studio's light alone, as image-based lighting (step 7a): no part shadows or reflects
    /// another. Fast enough for every window frame.
    case studio
    /// The studio's light traced through the movement with hardware ray tracing (step 7b-1):
    /// parts reflect each other and shadow the studio. Each pixel averages this many random
    /// paths: few give a grainy image, many a clean one.
    case rayTraced(samplesPerPixel: Int)

    /// Enough for a clean still at the window's size: the grain left is below what the
    /// reference images' tolerance notices (chosen from renders at 64, 128, 256 and 512).
    public static let stillSamplesPerPixel = 256
}

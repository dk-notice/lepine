// Temporal accumulation for ray-traced window frames (step 7b-2; the owner chose it over
// MetalFX's denoiser as the window's default, 2026-12-05).
//
// Each pixel keeps a running mean of the last frames' ray-traced light, followed to where its
// point was a frame ago by the motion vectors (the reprojection of temporal anti-aliasing,
// Karis 2014). What is averaged is only the difference from the studio-only light, which every
// frame computes exactly: on open faces the difference is zero, so they stay as sharp and quick
// as the step 7a picture, lamp highlights included; only shadows and the reflections of other
// parts, the grainy parts of a frame, are averaged, so only they can lag behind a moving part.
//
// The past is used only where it shows the same surface: each of the four history pixels around
// the point's last position counts only if its stored view depth matches the depth the point had
// then. Where none does (a part has just moved out of the way), the pixel starts again. A pixel
// with little history takes the mean of its neighbors on the same surface this frame instead of
// its own single sample, shrinking as frames build up (the disocclusion blur of SVGF, Schied et
// al. 2017): behind the swinging balance, a band of plate is uncovered every frame.
//
// How long the mean may run (step 14b-2): up to `maxFrames` (32) where the light may be changing,
// up to `longFrames` (1024) where it can't, so still plates and bridges keep settling towards a
// clean still. A pixel can't change while the camera and the materials stay as they were and none of its paths have crossed
// a moving part's space (the tracer marks those in the studio light's alpha) for `settleFrames`
// frames: by then the short mean has forgotten all but (31/32)^128, 2%, of what was there
// before, and the long mean starts from that. Each pixel keeps that count (its age) beside its
// depth, followed by the motion vectors as the mean is. A pixel the paths touch only now and then
// (a moving part's sweep seen at a grazing angle) drops back to 32 frames the moment one does.
//
// A value that isn't finite (infinite or not-a-number) never enters the mean (step 12-3): a
// running mean keeps one for good, and the history taps and the neighbors' blur would spread it
// to the pixels around, which once showed as green patches in the window. A bad sample counts as
// no sample, a bad history pixel as no history, and a tap of weight 0 isn't read at all
// (0 × not-a-number is not-a-number).
#include <metal_stdlib>
#include "Finite.h"
using namespace metal;

// Twin of AccumulationUniforms in TemporalAccumulation.swift.
struct AccumulationUniforms {
    uint reset;            // nonzero: ignore the history (the first frame, or after a change)
    float maxFrames;       // frames in the running mean at most: more is smoother but lags more
    float depthTolerance;  // largest relative depth difference still taken as the same surface
    uint fillsBackground;  // nonzero: uncovered pixels get `background`, for MetalFX's scaler (step 14a)
    uint sceneChanged;     // nonzero: the view or a material changed since last frame, so any light may have
    float longFrames;      // frames in the mean at most where nothing can have changed
    float settleFrames;    // frames without a moving part or camera move before the mean runs long
    float4 background;
};

// This frame's difference from the studio light, averaged over the pixels within `radius` that
// show the same surface (depth within 1% and normals within about 25°) and are finite.
static float3 neighborhoodDifference(uint2 pixel, int radius, float depth, float3 normal,
                                     texture2d<float, access::read> estimate,
                                     texture2d<float, access::read> studio,
                                     texture2d<float, access::read> depths,
                                     texture2d<float, access::read> normals) {
    int width = estimate.get_width(), height = estimate.get_height();
    float3 sum = 0;
    float count = 0;
    for (int dy = -radius; dy <= radius; dy++) {
        for (int dx = -radius; dx <= radius; dx++) {
            int2 p = int2(pixel) + int2(dx, dy);
            if (p.x < 0 || p.y < 0 || p.x >= width || p.y >= height) continue;
            float d = depths.read(uint2(p)).x;
            if (d == 0 || abs(d - depth) > 0.01 * depth) continue;
            if (dot(normalize(normals.read(uint2(p)).xyz), normal) < 0.9) continue;
            float3 difference = estimate.read(uint2(p)).rgb - studio.read(uint2(p)).rgb;
            if (!isFinite(difference)) continue;
            sum += difference;
            count += 1;
        }
    }
    return sum / max(count, 1.0);  // 0 when no pixel counts, not even the pixel itself
}

kernel void accumulateLight(texture2d<float, access::read> estimate [[texture(0)]],
                            texture2d<float, access::read> studio [[texture(1)]],
                            texture2d<float, access::read> motion [[texture(2)]],
                            texture2d<float, access::read> depths [[texture(3)]],
                            texture2d<float, access::read> previousDifference [[texture(4)]],
                            texture2d<float, access::read> previousDepth [[texture(5)]],
                            texture2d<float, access::write> difference [[texture(6)]],
                            texture2d<float, access::write> depth [[texture(7)]],
                            texture2d<float, access::write> light [[texture(8)]],
                            texture2d<float, access::read> normals [[texture(9)]],
                            texture2d<float, access::read> previousAge [[texture(10)]],
                            texture2d<float, access::write> age [[texture(11)]],
                            constant AccumulationUniforms &u [[buffer(0)]],
                            uint2 pixel [[thread_position_in_grid]]) {
    uint width = light.get_width(), height = light.get_height();
    if (pixel.x >= width || pixel.y >= height) return;
    float2 d = depths.read(pixel).xy;  // (view depth now, view depth last frame); 0 = background
    if (d.x == 0) {
        difference.write(float4(0), pixel);
        depth.write(float4(0), pixel);
        age.write(float4(0), pixel);
        // Alpha 0: the tone-mapping pass draws the background. MetalFX's scaler keeps no such
        // marker, so a frame it enlarges gets the background's light written in.
        light.write(u.fillsBackground ? u.background : float4(0), pixel);
        return;
    }
    float3 exact = studio.read(pixel).rgb;
    float3 now = estimate.read(pixel).rgb - exact;

    float3 mean = 0;
    float frames = 0;
    float settled = 255;  // the fewest frames any history tap has gone unchanged (stored as n / 255)
    if (!u.reset) {
        // The point's position last frame, in pixels; history pixel centers sit at i + 0.5.
        float2 previous = float2(pixel) + 0.5 + motion.read(pixel).xy - 0.5;
        int2 base = int2(floor(previous));
        float2 f = previous - floor(previous);
        float weightSum = 0;
        for (int i = 0; i < 4; i++) {
            int2 offset = int2(i & 1, i >> 1);
            int2 p = base + offset;
            if (p.x < 0 || p.y < 0 || p.x >= int(width) || p.y >= int(height)) continue;
            float pd = previousDepth.read(uint2(p)).r;
            if (pd == 0 || abs(pd - d.y) > u.depthTolerance * d.y) continue;
            float w = (offset.x ? f.x : 1 - f.x) * (offset.y ? f.y : 1 - f.y);
            if (w <= 0) continue;
            float4 h = previousDifference.read(uint2(p));
            if (!isFinite(h.rgb) || !isFinite(h.a)) continue;
            mean += w * h.rgb;
            frames += w * h.a;
            weightSum += w;
            settled = min(settled, round(previousAge.read(uint2(p)).r * 255));
        }
        if (weightSum > 1e-3) {
            mean /= weightSum;
            frames /= weightSum;
        } else {
            mean = 0;
            frames = 0;
        }
    }
    // Frames since this pixel's light last could change: 0 with no history.
    bool unchanged = frames > 0 && !u.sceneChanged && studio.read(pixel).a > 0;
    settled = unchanged ? min(settled + 1, 255.0) : 0;
    float cap = settled >= u.settleFrames ? u.longFrames : u.maxFrames;
    float held = frames;
    frames = min(frames + 1, cap);
    // Radius 3 (a 7 × 7 block) for a pixel's first two frames, 1 for its next two, then none.
    if (frames <= 4) {
        now = neighborhoodDifference(pixel, frames <= 2 ? 3 : 1, d.x, normalize(normals.read(pixel).xyz),
                                     estimate, studio, depths, normals);
    } else if (!isFinite(now)) {
        // No sample this frame: the mean and its count stay as they were (held > 4 here), the
        // count within this frame's cap.
        now = mean;
        frames = min(held, cap);
    }
    mean += (now - mean) / frames;
    difference.write(float4(mean, frames), pixel);
    depth.write(float4(d.x), pixel);
    age.write(float4(settled / 255), pixel);
    light.write(float4(exact + mean, 1), pixel);
}

#include "LayoutCheck.h"

kernel void layoutOfAccumulation(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(AccumulationUniforms);
    LAYOUT_FIELD(AccumulationUniforms, reset);
    LAYOUT_FIELD(AccumulationUniforms, maxFrames);
    LAYOUT_FIELD(AccumulationUniforms, depthTolerance);
    LAYOUT_FIELD(AccumulationUniforms, fillsBackground);
    LAYOUT_FIELD(AccumulationUniforms, sceneChanged);
    LAYOUT_FIELD(AccumulationUniforms, longFrames);
    LAYOUT_FIELD(AccumulationUniforms, settleFrames);
    LAYOUT_FIELD(AccumulationUniforms, background);
}

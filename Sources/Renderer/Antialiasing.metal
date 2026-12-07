// Antialiasing (step 7d-1): smooth edges on thin teeth, hairspring coils and printing.
//
// Stills are supersampled: the scene is drawn again for each point of a pattern inside the pixel
// (the camera shifted by a fraction of a pixel) and the results averaged (`addStillSample`; the
// ray-traced still does the same per batch of paths, in `traceStudioLight`).
//
// Window frames can't afford that, so they spread the points over time instead: temporal
// antialiasing (`resolveAntialiasing`). Each frame the camera is shifted to the next point of the
// pattern, and the frame is blended into the picture so far, read from where each point was last
// frame (the motion vectors). Where the picture so far shows something this frame doesn't (a part
// has moved away), the history is pulled back towards the colors around the pixel this frame, so
// it can't leave a trail. The method is Karis's ("High Quality Temporal Supersampling",
// SIGGRAPH 2014 course), with Salvi's variance clipping (GDC 2016), Pedersen's clip towards the
// box's center ("Temporal Reprojection Anti-Aliasing in INSIDE", GDC 2016) and a Catmull-Rom
// history read in Jimenez's five-tap form ("Filmic SMAA", SIGGRAPH 2016), which keeps the picture
// from softening while the camera turns.
#include <metal_stdlib>
#include "Finite.h"
using namespace metal;

// A pixel's light, with the background's light where nothing covers it (alpha 0): averaging an
// edge then blends the part into the background.
static float3 lightAt(texture2d<float, access::read> light, int2 p, float3 background) {
    p = clamp(p, int2(0), int2(light.get_width(), light.get_height()) - 1);
    float4 c = light.read(uint2(p));
    // The ray-traced estimate subtracts blocked light and can dip just below zero in one pixel.
    // A value that isn't finite would stay in the history for good: the whole pixel taken as
    // dark (zeroing only the bad channels once turned a patch green, step 12-3).
    if (c.a == 0) return background;
    return isFinite(c.rgb) ? max(c.rgb, 0.0) : float3(0);
}

// Twin of StillSampleUniforms in Supersampling.swift.
struct StillSampleUniforms {
    uint first;         // nonzero: start the sum afresh
    float weight;       // this sample's share of the still: one over the number of points
    float4 background;  // the light that tone-maps to the background color
};

kernel void addStillSample(texture2d<float, access::read> light [[texture(0)]],
                           texture2d<float, access::read_write> sum [[texture(1)]],
                           constant StillSampleUniforms &u [[buffer(0)]],
                           uint2 pixel [[thread_position_in_grid]]) {
    if (pixel.x >= sum.get_width() || pixel.y >= sum.get_height()) return;
    float3 before = u.first ? float3(0) : sum.read(pixel).rgb;
    sum.write(float4(before + u.weight * lightAt(light, int2(pixel), u.background.rgb), 1), pixel);
}

// Twin of AntialiasingUniforms in TemporalAntialiasing.swift.
struct AntialiasingUniforms {
    uint reset;           // nonzero: no usable history (the first frame, or after a change)
    float currentWeight;  // this frame's share of the result
    float clipWidth;      // the box the history must stay in, in standard deviations of the neighbors
    float4 background;    // the light that tone-maps to the background color
};

static float largest(float3 c) { return max(c.r, max(c.g, c.b)); }

// Karis 2014: light divided by 1 + its brightest channel before blending, and multiplied back
// after, so a lamp's highlight 500 times brighter than its neighbors doesn't outweigh them all and
// leave the edge beside it jagged.
static float3 compress(float3 c) { return c / (1 + largest(c)); }
static float3 expand(float3 c) { return c / max(1 - largest(c), 1e-3); }

// Luma and two color differences: the box below is tighter around the neighbors' colors here than
// in RGB, so it rejects more of a wrong history.
static float3 toYCoCg(float3 c) {
    return float3(dot(c, float3(0.25, 0.5, 0.25)), dot(c, float3(0.5, 0, -0.5)), dot(c, float3(-0.25, 0.5, -0.25)));
}
static float3 fromYCoCg(float3 c) { return float3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }

// The history at `position` (pixels), read with a Catmull-Rom filter from five bilinear taps.
static float3 historyAt(texture2d<float> history, float2 position) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 size = float2(history.get_width(), history.get_height());
    float2 center = floor(position - 0.5) + 0.5;
    float2 f = position - center;
    float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    float2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    float2 w3 = f * f * (-0.5 + 0.5 * f);
    float2 w12 = w1 + w2;
    float2 p0 = (center - 1) / size, p3 = (center + 2) / size, p12 = (center + w2 / w12) / size;
    float3 sum = history.sample(s, float2(p12.x, p0.y)).rgb * (w12.x * w0.y)
        + history.sample(s, float2(p0.x, p12.y)).rgb * (w0.x * w12.y)
        + history.sample(s, p12).rgb * (w12.x * w12.y)
        + history.sample(s, float2(p3.x, p12.y)).rgb * (w3.x * w12.y)
        + history.sample(s, float2(p12.x, p3.y)).rgb * (w12.x * w3.y);
    float weight = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return max(sum / weight, 0.0);  // the filter's negative lobes can overshoot below zero
}

// `h` pulled straight towards the box's center until it is inside the box.
static float3 clipToBox(float3 h, float3 low, float3 high) {
    float3 center = 0.5 * (high + low);
    float3 extent = 0.5 * (high - low) + 1e-5;
    float3 v = h - center;
    float m = largest(abs(v / extent));
    return m > 1 ? center + v / m : h;
}

// One window frame's resolve. `light` is this frame's light, drawn with the camera shifted; the
// history and its next version hold compressed light; `output` gets the result as light again, the
// background included, for the tone-mapping pass.
kernel void resolveAntialiasing(texture2d<float, access::read> light [[texture(0)]],
                                texture2d<float, access::read> motion [[texture(1)]],
                                texture2d<float, access::read> depths [[texture(2)]],
                                texture2d<float> history [[texture(3)]],
                                texture2d<float, access::write> nextHistory [[texture(4)]],
                                texture2d<float, access::write> output [[texture(5)]],
                                constant AntialiasingUniforms &u [[buffer(0)]],
                                uint2 pixel [[thread_position_in_grid]]) {
    uint width = output.get_width(), height = output.get_height();
    if (pixel.x >= width || pixel.y >= height) return;
    // The neighbors' mean and spread, and the nearest surface among them: a part's outline then
    // moves with the part, rather than with the background beside it (Karis 2014).
    float3 sum = 0, sumOfSquares = 0, low = INFINITY, high = -INFINITY, center = 0;
    int2 nearest = int2(pixel);
    float nearestDepth = INFINITY;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 p = int2(pixel) + int2(dx, dy);
            float3 c = toYCoCg(compress(lightAt(light, p, u.background.rgb)));
            if (dx == 0 && dy == 0) center = c;
            sum += c;
            sumOfSquares += c * c;
            low = min(low, c);
            high = max(high, c);
            int2 q = clamp(p, int2(0), int2(width, height) - 1);
            float d = depths.read(uint2(q)).x;  // 0: nothing there
            if (d > 0 && d < nearestDepth) {
                nearestDepth = d;
                nearest = q;
            }
        }
    }
    float3 result = center;
    float2 previous = float2(pixel) + 0.5 + motion.read(uint2(nearest)).xy;
    if (!u.reset && all(previous >= 0) && previous.x <= width && previous.y <= height) {
        float3 mean = sum / 9;
        float3 spread = sqrt(max(sumOfSquares / 9 - mean * mean, 0.0));
        float3 boxLow = max(mean - u.clipWidth * spread, low);
        float3 boxHigh = min(mean + u.clipWidth * spread, high);
        float3 h = clipToBox(toYCoCg(historyAt(history, previous)), boxLow, boxHigh);
        result = mix(h, center, u.currentWeight);
    }
    float3 rgb = max(fromYCoCg(result), 0.0);
    nextHistory.write(float4(rgb, 1), pixel);
    output.write(float4(expand(rgb), 1), pixel);
}

#include "LayoutCheck.h"

kernel void layoutOfAntialiasing(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(StillSampleUniforms);
    LAYOUT_FIELD(StillSampleUniforms, first);
    LAYOUT_FIELD(StillSampleUniforms, weight);
    LAYOUT_FIELD(StillSampleUniforms, background);
    LAYOUT_SIZE(AntialiasingUniforms);
    LAYOUT_FIELD(AntialiasingUniforms, reset);
    LAYOUT_FIELD(AntialiasingUniforms, currentWeight);
    LAYOUT_FIELD(AntialiasingUniforms, clipWidth);
    LAYOUT_FIELD(AntialiasingUniforms, background);
}

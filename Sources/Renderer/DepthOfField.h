// Depth of field's shared rules (step 7d-2): the lens's uniforms, the blur a depth gets, and the
// final blend of the sharp and blurred light, which the tone-mapping pass does as it reads each
// pixel (Shaders.metal), saving a full-size image written and read again. How the whole works:
// DepthOfField.metal.
#pragma once
#include <metal_stdlib>
#include "Finite.h"

// Twin of DepthOfFieldUniforms in DepthOfField.swift.
struct DepthOfFieldUniforms {
    float focusDistance;      // mm along the view: what is sharp
    float blurScale;          // a disc's radius in full-size pixels is this × |depth − focus| / depth
    float largestRadius;      // full-size pixels: no disc is larger
    float sampleDensity;      // samples per square half-size pixel of the gather's disc
    uint carriesBackground;   // nonzero: the light has the background in it already
    metal::float4 background; // the light that tone-maps to the background color
};

// A depth for "nothing here", larger than any part's, within a half float's range: the
// background, compared as far behind everything.
constant float nothingHere = 60000;

// The radius of a point's disc, in full-size pixels. The background is as if infinitely far, so
// as blurred as anything can be: a blurred part's edge then blurs both ways, into the background
// and the background into it, rather than the part seeming to grow.
static inline float blurRadius(float depth, constant DepthOfFieldUniforms &u) {
    float spread = depth >= nothingHere ? 1 : metal::abs(depth - u.focusDistance) / depth;
    return metal::min(u.blurScale * spread, u.largestRadius);
}

// A full-size pixel's light, the background where nothing covers it.
static inline metal::float3 lightAt(metal::texture2d<float, metal::access::read> light, metal::uint2 p,
                                    constant DepthOfFieldUniforms &u) {
    float4 c = light.read(p);
    if (c.a == 0 && !u.carriesBackground) return u.background.rgb;
    // The ray-traced estimate can dip just below zero, or (rarely) not be a number: dark (the
    // whole pixel, as in Antialiasing.metal's `lightAt`). A rare
    // bright sample is capped below a half float's largest (65504), so the half-size images can't
    // hold infinity, which the blend would turn into a NaN; tone-mapped, the cap is white anyway.
    float3 clean = isFinite(c.rgb) ? metal::max(c.rgb, 0.0) : metal::float3(0);
    return metal::min(clean, 60000.0);
}

static inline float depthAt(metal::texture2d<float, metal::access::read> depths, metal::uint2 p) {
    float d = depths.read(p).x;
    return d > 0 ? d : nothingHere;
}

// Back to full size, for the pixel at `pixel`: the half-size blur where the pixel is blurred;
// where it is sharp, its own full-size light, changed only as much as the gather changed its
// half-size light (by a veil from in front), a blend between. Of the four half-size pixels round
// it, a sharp one counts only if its depth is near the pixel's own (a bilateral upsample), so a
// sharp part's color doesn't bleed onto the blurred background beside it; a blurred one counts
// whatever its depth, so a blurred edge stays smooth across the outline.
static inline metal::float3 composedLight(metal::texture2d<float, metal::access::read> light,
                                          metal::texture2d<float, metal::access::read> depths,
                                          metal::texture2d<float, metal::access::read> halved,
                                          metal::texture2d<float, metal::access::read> blurred,
                                          constant DepthOfFieldUniforms &u, metal::uint2 pixel) {
    using namespace metal;
    // The depths are drawn with the camera jittered a fraction of a pixel each frame for the
    // antialiasing, while the light is resolved onto the pixels: at the outline of a sharp part in
    // front of a blurred one, the pixel's own depth would flip between the two from frame to frame,
    // and the blend with it, a flicker. So a pixel takes a neighbor's depth where that is both
    // nearer and sharper: the sharp part's outline then holds still. (Not where the nearer part is
    // the blurred one: its edge spreads over what lies behind anyway.)
    int2 lastFull = int2(depths.get_width(), depths.get_height()) - 1;
    float depth = depthAt(depths, pixel);
    float ownRadius = blurRadius(depth, u);
    for (int i = 0; i < 4; i++) {
        int2 step = int2(i == 0 ? 1 : i == 1 ? -1 : 0, i == 2 ? 1 : i == 3 ? -1 : 0);
        float neighbor = depthAt(depths, uint2(clamp(int2(pixel) + step, int2(0), lastFull)));
        float radius = blurRadius(neighbor, u);
        if (neighbor < depth && radius < ownRadius) { depth = neighbor; ownRadius = radius; }
    }
    float2 position = (float2(pixel) + 0.5) / 2 - 0.5;
    int2 base = int2(floor(position));
    float2 f = position - float2(base);
    int2 last = int2(halved.get_width(), halved.get_height()) - 1;
    float3 sum = 0, plain = 0, unblurredSum = 0, unblurredPlain = 0;
    float weights = 0;
    for (int i = 0; i < 4; i++) {
        int2 offset = int2(i & 1, i >> 1);
        uint2 p = uint2(clamp(base + offset, int2(0), last));
        float bilinear = (offset.x ? f.x : 1 - f.x) * (offset.y ? f.y : 1 - f.y);
        float4 h = halved.read(p);
        float relative = abs(h.a - depth) / depth;
        float sameDepth = 1 / (1 + 1e4 * relative * relative);  // 1% off: a half
        float w = bilinear * max(sameDepth, smoothstep(1.0, 2.0, blurRadius(h.a, u)));
        float3 b = blurred.read(p).rgb;
        sum += w * b;
        plain += bilinear * b;
        unblurredSum += w * h.rgb;
        unblurredPlain += bilinear * h.rgb;
        weights += w;
    }
    // None at its depth (a sliver thinner than a half-size pixel): plain bilinear.
    bool atItsDepth = weights > 1e-3;
    float3 b = atItsDepth ? sum / weights : plain;
    float3 unblurred = atItsDepth ? unblurredSum / weights : unblurredPlain;
    float3 sharp = lightAt(light, pixel, u);
    // A disc under a pixel and a half wide is sharp at half size too; the half-size image itself is
    // a little soft, so it takes over only from there.
    float own = smoothstep(1.0, 2.0, blurRadius(depth, u));
    float3 veiled = max(sharp + (b - unblurred), 0.0);
    return mix(veiled, b, own);
}

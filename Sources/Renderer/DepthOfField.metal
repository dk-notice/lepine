// Depth of field (step 7d-2): parts nearer or farther than the focus blur as through a real lens.
//
// A post-process on the finished light, from each pixel's distance along the view (`depths`, x).
// Each point would spread into a disc on the image, its circle of confusion, of a radius set by a
// thin lens (`blurRadius`; DepthOfField.swift works out the scale). The discs are gathered rather
// than scattered: a pixel looks round itself on a spiral and takes in each sample whose own disc
// reaches it. This is Dennis Gustafsson's single-pass method ("Bokeh depth of field in a single
// pass", 2018), with three changes for speed and edges, as in Jimenez's "Next Generation Post
// Processing in Call of Duty: Advanced Warfare" (SIGGRAPH 2014): the gather runs at half size, the
// spiral stops at the largest disc in the pixel's neighborhood (tiles of `tileSize`, so a sharp
// region costs little), and a sharp pixel keeps its full-size light, only veiled by blur from
// in front.
//
// Two rules keep edges right, as a lens's occlusion does. A sample behind the pixel counts only
// as far as the pixel's own disc reaches: a sharp part keeps its outline against a blurred
// background, and a blurred part's edge lets what is behind it show through over its own blur
// (Gustafsson lets it reach twice as far, which widens edges against the background). A sample in
// front spreads by its own disc, so a blurred part in front veils what is behind it, sharp or not.
#include <metal_stdlib>
#include "DepthOfField.h"
using namespace metal;

// Full size to half: each 2 × 2 block's light averaged, and its nearest depth, so a part's
// outline keeps the part's depth.
// Depths of a frame traced smaller than the window (step 14a, dynamic resolution) brought to
// the window's size, each pixel taking the nearest traced one: the blur then reads them by the
// window's pixels, like any other frame's.
kernel void enlargeDepths(texture2d<float, access::read> traced [[texture(0)]],
                          texture2d<float, access::write> enlarged [[texture(1)]],
                          uint2 pixel [[thread_position_in_grid]]) {
    uint2 size = uint2(enlarged.get_width(), enlarged.get_height());
    if (pixel.x >= size.x || pixel.y >= size.y) return;
    uint2 tracedSize = uint2(traced.get_width(), traced.get_height());
    uint2 p = min(uint2((float2(pixel) + 0.5) * float2(tracedSize) / float2(size)), tracedSize - 1);
    enlarged.write(traced.read(p), pixel);
}

kernel void halveForDepthOfField(texture2d<float, access::read> light [[texture(0)]],
                                 texture2d<float, access::read> depths [[texture(1)]],
                                 texture2d<float, access::write> halved [[texture(2)]],
                                 constant DepthOfFieldUniforms &u [[buffer(0)]],
                                 uint2 pixel [[thread_position_in_grid]]) {
    if (pixel.x >= halved.get_width() || pixel.y >= halved.get_height()) return;
    uint2 last = uint2(light.get_width(), light.get_height()) - 1;
    float3 sum = 0;
    float nearest = nothingHere;
    for (uint i = 0; i < 4; i++) {
        uint2 p = min(pixel * 2 + uint2(i & 1, i >> 1), last);
        sum += lightAt(light, p, u);
        nearest = min(nearest, depthAt(depths, p));
    }
    halved.write(float4(sum / 4, nearest), pixel);
}

// Tiles of half-size pixels whose largest disc bounds the gather's spiral. A disc can reach a
// pixel from the next tile, so the gather reads the 3 × 3 tiles round its own: the largest disc
// must fit in one tile (`largestRadius` ≤ 2 × `tileSize`). The background's disc is left out: what
// lies behind a pixel counts only within the pixel's own disc, and nothing lies behind the
// background, so its disc never decides how far to look; counted, it would send every background
// pixel round the largest spiral.
constant uint tileSize = 20;

kernel void findLargestBlur(texture2d<float, access::read> halved [[texture(0)]],
                            texture2d<float, access::write> tiles [[texture(1)]],
                            constant DepthOfFieldUniforms &u [[buffer(0)]],
                            uint2 tile [[thread_position_in_grid]]) {
    if (tile.x >= tiles.get_width() || tile.y >= tiles.get_height()) return;
    uint2 size = uint2(halved.get_width(), halved.get_height());
    float largest = 0;
    for (uint y = tile.y * tileSize; y < min((tile.y + 1) * tileSize, size.y); y++) {
        for (uint x = tile.x * tileSize; x < min((tile.x + 1) * tileSize, size.x); x++) {
            float depth = halved.read(uint2(x, y)).a;
            if (depth < nothingHere) largest = max(largest, blurRadius(depth, u));
        }
    }
    tiles.write(float4(largest), tile);
}

// The gather, at half size: the blurred light.
kernel void gatherDepthOfField(texture2d<float> halved [[texture(0)]],
                               texture2d<float, access::read> tiles [[texture(1)]],
                               texture2d<float, access::write> blurred [[texture(2)]],
                               constant DepthOfFieldUniforms &u [[buffer(0)]],
                               uint2 pixel [[thread_position_in_grid]]) {
    int2 size = int2(halved.get_width(), halved.get_height());
    if (int(pixel.x) >= size.x || int(pixel.y) >= size.y) return;
    float4 center = halved.read(pixel);
    float centerDepth = center.a;
    float centerSize = blurRadius(centerDepth, u) / 2;  // in half-size pixels from here on

    int2 tile = int2(pixel / tileSize);
    int2 tileCount = int2(tiles.get_width(), tiles.get_height());
    float reach = 0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 t = clamp(tile + int2(dx, dy), int2(0), tileCount - 1);
            reach = max(reach, tiles.read(uint2(t)).x / 2);
        }
    }

    // Light is read between the half-size pixels (bilinear), so a small bright highlight spreads
    // into a smooth disc rather than a scatter of points where the spiral happened to land; but
    // only where the four pixels read lie at one depth: across an outline, the nearest pixel, so a
    // sharp part's light isn't mixed into the sample of what lies behind it. Depth is always read
    // at the nearest pixel, since a depth between a part and what lies behind it is neither.
    constexpr sampler between(filter::linear, address::clamp_to_edge);
    float2 texel = 1 / float2(size);
    float3 color = center.rgb;
    float total = 1;
    // A golden-angle spiral evenly covering the disc of radius `reach` (Vogel's: the k-th of n
    // samples at radius reach × √((k + ½) / n), turned by the golden angle each time, as
    // Gustafsson's spiral but with a set count): `sampleDensity` samples a square half-size pixel,
    // at least 12 for a small blur, at most 160 for a large one.
    const float goldenAngle = 2.39996323;
    int n = reach > 0.25 ? clamp(int(ceil(M_PI_F * reach * reach * u.sampleDensity)), 12, 160) : 0;
    for (int k = 0; k < n; k++) {
        float radius = reach * sqrt((k + 0.5) / n);
        float angle = k * goldenAngle;
        float2 at = float2(pixel) + 0.5 + float2(cos(angle), sin(angle)) * radius;
        // The four depths the bilinear read spans, in gather's order: (left, lower), (right,
        // lower), (right, upper), (left, upper), "upper" being the smaller row; the nearest of
        // them is the one `at` lies in.
        float4 around = halved.gather(between, at * texel, int2(0), component::w);
        float2 side = step(0.5, fract(at - 0.5));
        float sampleDepth = side.y > 0 ? (side.x > 0 ? around.y : around.x) : (side.x > 0 ? around.z : around.w);
        float spread = max(max(around.x, around.y), max(around.z, around.w))
            - min(min(around.x, around.y), min(around.z, around.w));
        float3 sampleLight = spread < 0.02 * sampleDepth
            ? halved.sample(between, at * texel).rgb
            : halved.read(uint2(clamp(int2(floor(at)), int2(0), size - 1))).rgb;
        float sampleSize = blurRadius(sampleDepth, u) / 2;
        bool inFront = sampleDepth < centerDepth;
        if (!inFront) sampleSize = centerSize;
        // How much the sample's disc covers this pixel, softened over a pixel.
        float covers = smoothstep(radius - 0.5, radius + 0.5, sampleSize);
        color += mix(color / total, sampleLight, covers);
        total += 1;
    }
    blurred.write(float4(color / total, 1), pixel);
}

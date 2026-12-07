// Cast shadows without ray tracing (step 13b-1): the studio's softbox and two lamps
// (`ShadowLights`) each see the scene into a shadow map, the depth of the nearest surface along
// their direction (`ShadowMaps`, ShadowMaps.metal), and the studio-lit shading (StudioLight.h)
// takes away each light's share where its map says something is in the way.
//
// The shadows' edges are percentage-closer soft shadows (Fernando, "Percentage-Closer Soft
// Shadows", NVIDIA, SIGGRAPH 2005 sketch): the blockers' mean depth near the point gives how far
// they are from it, and that distance times the light's width across the sky gives the edge's
// width, over which the map is filtered. Each light is an ellipse (its long and short axes are the
// map's u and v), so the softbox's edges are softer than the lamps'. The sample points lie on a
// Vogel spiral turned in each pixel by interleaved gradient noise (Jimenez, "Next Generation Post
// Processing in Call of Duty: Advanced Warfare", SIGGRAPH 2014), which the window's temporal
// antialiasing and a still's supersampling average out.
#pragma once
#include <metal_stdlib>

// ShadowLights.count: how many lights cast shadows.
#define SHADOW_LIGHT_COUNT 3

// Whether the studio-lit pass casts shadows: a function constant, so one shader makes both
// pipelines (`ShadowMaps` asks for it; unset, it is off).
constant bool castShadowsValue [[function_constant(0)]];
constant bool castShadows = is_function_constant_defined(castShadowsValue) && castShadowsValue;

// One light's map. Twin of `ShadowLight` in ShadowMaps.swift.
struct ShadowLight {
    metal::float4x4 toMap;  // world to (u, v, depth, 1): the map's texture coordinates, and depth
                            // from 0 on the light's side to 1
    metal::float3 direction; // world, towards the light
    metal::float2 spread;   // the tangent of the light's half-width along u and v
    float texelsPerMM;      // across the map
    float depthPerMM;       // along the light
};

// Twin of `ShadowUniforms` in ShadowMaps.swift.
struct ShadowUniforms {
    ShadowLight lights[SHADOW_LIGHT_COUNT];
    uint seed;              // turns the sample spiral differently in each frame or supersample
    float bias;             // mm along the light a blocker must be nearer than the point
    float strength;         // the share of a blocked light taken away: 1 all of it
};

// The blocker search looks for blockers up to this far from the point along the light, in mm:
// a part further away casts so soft a shadow from the softbox that it hardly shows, and a wider
// search misses thin blockers between its samples. And no further than this many texels.
constant float farthestBlocker = 3;
constant float largestSearchTexels = 32;
// Each search sample gathers four texels.
constant int searchSamples = 16;
// The edges' filter spreads no wider than this many texels: past it 16 samples are too sparse.
constant float largestFilterTexels = 64;
constant int filterSamples = 16;

// Interleaved gradient noise: a value in [0, 1) that changes evenly from pixel to pixel.
static inline float gradientNoise(metal::float2 pixel) {
    return metal::fract(52.9829189 * metal::fract(metal::dot(pixel, metal::float2(0.06711056, 0.00583715))));
}

// Point i of n on a Vogel spiral filling the unit disc evenly, turned by `turn` radians.
static inline metal::float2 vogelPoint(int i, int n, float turn) {
    float r = metal::sqrt((float(i) + 0.5) / float(n));
    float a = float(i) * 2.39996323 + turn;  // the golden angle
    return r * metal::float2(metal::cos(a), metal::sin(a));
}

// How much of `light` reaches the point p (world, normal n): 1 in the open, 0 in full shadow;
// x for its diffuse light and y for its reflection.
//
// The diffuse light comes from the whole light, so its share is the light's disc seen past the
// blockers, as PCSS has it. A reflection shows only the part of the light near the reflected
// direction r (within the surface's lobe, about `lobe` wide as a tangent), so a polished surface
// is shadowed only where that part is blocked, not where the light's center is: on polished metal
// a part's shadow shows only inside the light's highlight, as with ray tracing. That part is
// found by the same blockers: seen from their mean distance, the direction to it crosses the map
// that much from the point (Karis's "representative point" for area lights, "Real Shading in
// Unreal Engine 4", SIGGRAPH 2013, applied to the shadow lookup).
//
// Each sample is compared with the surface's own plane at that place, not the point's depth
// (receiver plane depth bias: Isidoro, "Shadow Mapping: GPU-based Tips and Techniques", GDC
// 2006): across a wide filter a surface tilted towards the light is nearer the light than the
// point, and would shadow itself.
//
// A surface facing away from the light gets 1: the light's share there is the studio's spherical
// harmonics' ringing, not light, and taking it away would change the picture without shadows.
static inline metal::float2 lightVisibility(constant ShadowLight &light, constant ShadowUniforms &shadows,
                                            metal::depth2d_array<float> maps, uint slice,
                                            metal::float3 p, metal::float3 n, metal::float3 r, float lobe,
                                            float turn) {
    using namespace metal;
    float facing = dot(n, light.direction);
    if (facing <= 0) return 1;
    // Off the surface by a texel and a half, more where the light grazes it, so a surface
    // doesn't shadow itself between the map's texels.
    float texel = 1 / light.texelsPerMM;
    float3 q = p + n * (1.5 * texel * min(sqrt(1 - facing * facing) / facing + 1, 4.0));
    float4 m = light.toMap * float4(q, 1);
    if (any(m.xy < 0) || any(m.xy > 1)) return 1;
    float z = m.z - shadows.bias * light.depthPerMM;
    float2 toUV = 1 / float2(maps.get_width(), maps.get_height());
    // The map's axes in the world: its rows are them over its span (1 / depthPerMM): across
    // (u, v) and away from the light.
    float3 mapU = float3(light.toMap[0][0], light.toMap[1][0], light.toMap[2][0]) / light.depthPerMM;
    float3 mapV = float3(light.toMap[0][1], light.toMap[1][1], light.toMap[2][1]) / light.depthPerMM;
    float3 mapW = float3(light.toMap[0][2], light.toMap[1][2], light.toMap[2][2]) / light.depthPerMM;
    // The surface's depth change per texel across the map (mm per mm, then depth per texel);
    // n·w is −facing, never zero here.
    float2 slope = clamp(float2(dot(n, mapU), dot(n, mapV)) / facing, -4.0, 4.0)
        * (light.depthPerMM / light.texelsPerMM);

    // The blockers: the mean depth of what is nearer the light than the point, searched as far
    // as a blocker `farthestBlocker` away could shade it.
    constexpr sampler nearest(filter::nearest, address::clamp_to_edge);
    float2 search = clamp(light.spread * min(z / light.depthPerMM, farthestBlocker) * light.texelsPerMM,
                          1.0, largestSearchTexels);
    float blockers = 0, count = 0;
    for (int i = 0; i < searchSamples; i++) {
        float2 offset = vogelPoint(i, searchSamples, turn) * search;
        float4 d = maps.gather(nearest, m.xy + offset * toUV, slice);
        float plane = z + dot(slope, offset);
        for (int j = 0; j < 4; j++) {
            if (d[j] < plane) { blockers += d[j] - (plane - z); count += 1; }
        }
    }
    if (count == 0) return 1;
    // How far the blockers are from the point, in texels across the map per tangent.
    float reach = (z - blockers / count) / light.depthPerMM * light.texelsPerMM;

    constexpr sampler compare(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    // Diffuse: the whole light's disc at the blockers' distance.
    float2 radius = clamp(light.spread * reach, 1.0, largestFilterTexels);
    float diffuse = 0;
    for (int i = 0; i < filterSamples; i++) {
        float2 offset = vogelPoint(i, filterSamples, turn + 1.0) * radius;
        diffuse += maps.sample_compare(compare, m.xy + offset * toUV, slice, z + dot(slope, offset));
    }
    diffuse /= filterSamples;

    // Reflection: r across the light as tangents along the map's axes (its rows are the axes over
    // the map's span; the third points away from the light), kept within the light's ellipse.
    float3 across = float3(dot(r, mapU), dot(r, mapV), -dot(r, mapW));
    if (across.z <= 0) return float2(diffuse, diffuse);  // reflects away from the light: no share
    float2 t = across.xy / across.z;
    t /= max(1.0, length(t / light.spread));
    float2 center = t * reach;
    float2 spot = clamp(min(light.spread, float2(lobe)) * reach, 1.0, largestFilterTexels);
    float specular = 0;
    for (int i = 0; i < filterSamples; i++) {
        float2 offset = center + vogelPoint(i, filterSamples, turn + 2.0) * spot;
        specular += maps.sample_compare(compare, m.xy + offset * toUV, slice, z + dot(slope, offset));
    }
    return float2(diffuse, specular / filterSamples);
}

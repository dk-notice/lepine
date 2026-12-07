// Prefiltering the studio environment for image-based lighting, run once when the renderer
// starts. The technique is the "split sum" of Karis, "Real Shading in Unreal Engine 4"
// (SIGGRAPH 2013), as Filament uses it (google.github.io/filament/Filament.md.html, "Image based
// lights"): the environment blurred for each roughness, and a table (DFG) of how much a surface
// reflects for each viewing angle and roughness. Filtered importance sampling (Krivanek and
// Colbert, GPU Gems 3, ch. 20) keeps the studio's small, very bright lamps from speckling it.
//
// The environment is kept as an equirectangular image (longitude across, latitude down), not a
// cube map: one 2D texture whose mip levels hold the blur for each roughness, sampled with an
// explicit level, so its seam needs no care.
#include <metal_stdlib>
#include "EnvironmentMapping.h"
using namespace metal;

// Low-discrepancy points on the unit square (Hammersley), for evenly spread samples.
static float2 hammersley(uint i, uint count) {
    return float2(float(i) / float(count), float(reverse_bits(i)) * 2.3283064365386963e-10);
}

// A half-vector drawn in proportion to the GGX distribution of roughness a (= perceptual²),
// around +Z.
static float3 sampleGGX(float2 u, float a) {
    float phi = 2 * M_PI_F * u.x;
    float cosTheta = sqrt((1 - u.y) / (1 + (a * a - 1) * u.y));
    float sinTheta = sqrt(1 - cosTheta * cosTheta);
    return float3(sinTheta * cos(phi), sinTheta * sin(phi), cosTheta);
}

static float distributionGGX(float NoH, float a) {
    float a2 = a * a;
    float d = NoH * NoH * (a2 - 1) + 1;
    return a2 / (M_PI_F * d * d);
}

// Height-correlated Smith visibility (Filament, "Geometric shadowing").
static float visibilitySmithGGX(float NoV, float NoL, float a) {
    float a2 = a * a;
    float ggxL = NoV * sqrt((NoL - NoL * a2) * NoL + a2);
    float ggxV = NoL * sqrt((NoV - NoV * a2) * NoV + a2);
    return 0.5 / (ggxV + ggxL);
}

static float3x3 frameAround(float3 n) {
    float3 up = abs(n.z) < 0.999 ? float3(0, 0, 1) : float3(1, 0, 0);
    float3 t = normalize(cross(up, n));
    return float3x3(t, cross(n, t), n);
}

struct PrefilterParameters {
    float roughness;      // perceptual roughness of the level being written
    uint sampleCount;
    float sourceTexelSolidAngle;  // 4π / (width · height) of the source's level 0
};

// One level of the blurred environment: for each direction, the source as reflected by a surface
// of that roughness, seen head-on (Karis's assumption n = v = r).
kernel void prefilterEnvironment(texture2d<float, access::sample> source [[texture(0)]],
                                 texture2d<float, access::write> target [[texture(1)]],
                                 constant PrefilterParameters &p [[buffer(0)]],
                                 uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= target.get_width() || gid.y >= target.get_height()) return;
    constexpr sampler linear(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float2 uv = (float2(gid) + 0.5) / float2(target.get_width(), target.get_height());
    float3 n = directionFromEquirect(uv);
    if (p.roughness == 0) {
        // The source's level 1 is this level's size, each texel the average of four, so no lamp
        // falls between samples.
        target.write(source.sample(linear, uv, level(1)), gid);
        return;
    }
    float a = p.roughness * p.roughness;
    float3x3 frame = frameAround(n);
    float3 sum = 0;
    float weight = 0;
    for (uint i = 0; i < p.sampleCount; i++) {
        float3 h = frame * sampleGGX(hammersley(i, p.sampleCount), a);
        float3 l = 2 * dot(n, h) * h - n;
        float NoL = dot(n, l);
        if (NoL <= 0) continue;
        // With n = v, the sample's density is D / 4; one sample stands for 1 / (count · pdf) of
        // the sphere, so read the source at the level whose texels are about that size.
        float pdf = distributionGGX(dot(n, h), a) / 4;
        float sampleSolidAngle = 1 / (float(p.sampleCount) * pdf);
        float lod = max(0.5 * log2(sampleSolidAngle / p.sourceTexelSolidAngle) + 1, 0.0);
        sum += source.sample(linear, equirectFromDirection(l), level(lod)).rgb * NoL;
        weight += NoL;
    }
    target.write(float4(sum / weight, 1), gid);
}

// The DFG table, Filament's multiple-scattering form: x = ∫ Fc · G, y = ∫ G, where Fc is the
// Schlick factor (1 − v·h)⁵ and G the visibility-weighted sample; across: n·v, down: perceptual
// roughness. A surface then reflects mix(x, y, f0) of the blurred environment.
kernel void integrateDFG(texture2d<float, access::write> target [[texture(0)]],
                         constant uint &sampleCount [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= target.get_width() || gid.y >= target.get_height()) return;
    float NoV = (float(gid.x) + 0.5) / float(target.get_width());
    float roughness = (float(gid.y) + 0.5) / float(target.get_height());
    float a = roughness * roughness;
    float3 v = float3(sqrt(1 - NoV * NoV), 0, NoV);
    float2 r = 0;
    for (uint i = 0; i < sampleCount; i++) {
        float3 h = sampleGGX(hammersley(i, sampleCount), a);
        float3 l = 2 * dot(v, h) * h - v;
        float VoH = saturate(dot(v, h));
        float NoL = saturate(l.z);
        float NoH = saturate(h.z);
        if (NoL <= 0) continue;
        float g = 4 * visibilitySmithGGX(NoV, NoL, a) * NoL * VoH / NoH;
        float fc = pow(1 - VoH, 5);
        r += float2(g * fc, g);
    }
    target.write(float4(r / float(sampleCount), 0, 0), gid);
}

#include "LayoutCheck.h"

kernel void layoutOfEnvironment(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(PrefilterParameters);
    LAYOUT_FIELD(PrefilterParameters, roughness);
    LAYOUT_FIELD(PrefilterParameters, sampleCount);
    LAYOUT_FIELD(PrefilterParameters, sourceTexelSolidAngle);
}

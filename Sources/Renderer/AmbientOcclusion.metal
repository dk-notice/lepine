// Screen-space ambient occlusion for the studio-lit picture (step 7b-3): without ray tracing,
// each pixel is darkened by how enclosed its point is by the surfaces the image shows near it,
// so gaps, the plate under a wheel and the roots of teeth go dark. Ray tracing in the window
// kept the GPU busy enough to run the fans, so the non-ray-traced picture should look as good
// as it can.
//
// The estimate is McGuire, Mara and Luebke's "Scalable Ambient Obscurance" (HPG 2012): a few
// samples on a spiral around the pixel, each counting by how far it rises above the surface's
// tangent plane, fading out at a fixed radius in millimeters.
//
// Everything before the lighting is at half size, because occlusion changes slowly across the
// image and memory traffic was the cost (a first version with full-size layers took 1.2 ms more a
// frame at 4080 × 2422): the scene's distances from the camera are drawn at half size, the
// occlusion is estimated from them (normals rebuilt from neighboring distances) and smoothed by a
// blur that stays on one surface. Then the usual studio-lit pass reads it, choosing among the four
// nearest half-size samples those at its own distance (a joint bilateral upsampling). Diffuse light
// is multiplied by the occlusion; reflections by the "specular occlusion" Lagarde and de Rousiers
// derived from it (Moving Frostbite to PBR, 2014), which matters here because nearly every part is
// metal.
#include <metal_stdlib>
#include "MeshShading.h"
#include "Motion.h"
#include "StudioLight.h"
using namespace metal;

// Twin of OcclusionUniforms in ScreenSpaceOcclusion.swift.
struct OcclusionUniforms {
    float3 cameraPosition;
    float3 forward;            // the camera's axes in the world
    float3 right;
    float3 up;
    float tanHalfFieldOfView;  // vertical
    float aspectRatio;
    float radius;              // mm: how far a surface can occlude a point
    float bias;                // mm: height above the tangent plane that doesn't count
    float intensity;
    float largestPixelRadius;  // the spiral's radius in half-size pixels at most
};

// The first pass, at half size: each pixel's distance from the camera (0 where nothing is).
fragment float meshDistanceFragment(Fragment in [[stage_in]], constant FrameUniforms &frame [[buffer(1)]]) {
    return length(in.worldPosition - frame.cameraPosition);
}

// The direction from the camera through a point of an image of `size` pixels.
static float3 viewDirection(float2 position, uint2 size, constant OcclusionUniforms &u) {
    float2 ndc = float2(position.x / size.x * 2 - 1, 1 - position.y / size.y * 2);
    return normalize(u.forward + u.right * (ndc.x * u.tanHalfFieldOfView * u.aspectRatio)
                     + u.up * (ndc.y * u.tanHalfFieldOfView));
}

static float3 pointAt(int2 pixel, float distance, uint2 size, constant OcclusionUniforms &u) {
    return u.cameraPosition + distance * viewDirection(float2(pixel) + 0.5, size, u);
}

// The step from `p` towards its neighbor on the side whose distance is closer to its own, so a
// pixel at a part's outline takes its slope from its own part, not the one behind it.
static float3 slope(int2 pixel, int2 axis, float3 p, float d, texture2d<float, access::read> distances,
                    uint2 size, constant OcclusionUniforms &u) {
    int2 a = pixel + axis, b = pixel - axis;
    // A neighbor counts if it is inside the image and shows something.
    float da = all(a < int2(size)) ? distances.read(uint2(a)).r : 0;
    float db = all(b >= 0) ? distances.read(uint2(b)).r : 0;
    if (da != 0 && (db == 0 || abs(da - d) <= abs(db - d))) return pointAt(a, da, size, u) - p;
    if (db != 0) return p - pointAt(b, db, size, u);
    return 0;
}

constant int spiralSamples = 11;
constant float spiralTurns = 7;  // SAO's choice for 11 samples: few samples line up

// Writes (occlusion, distance) at half size; distance 0 is the background.
kernel void estimateOcclusion(texture2d<float, access::read> distances [[texture(0)]],
                              texture2d<float, access::write> occlusion [[texture(1)]],
                              constant OcclusionUniforms &u [[buffer(0)]],
                              uint2 q [[thread_position_in_grid]]) {
    uint2 size = uint2(distances.get_width(), distances.get_height());
    if (q.x >= size.x || q.y >= size.y) return;
    float d = distances.read(q).r;
    if (d == 0) {
        occlusion.write(float4(1, 0, 0, 0), q);
        return;
    }
    float3 direction = viewDirection(float2(q) + 0.5, size, u);
    float3 position = u.cameraPosition + d * direction;
    float3 normal = cross(slope(int2(q), int2(0, 1), position, d, distances, size, u),
                          slope(int2(q), int2(1, 0), position, d, distances, size, u));
    // A lone pixel has no slope: taken as facing the camera.
    normal = length_squared(normal) > 0 ? normalize(normal) : -direction;
    if (dot(normal, direction) > 0) normal = -normal;
    float viewDepth = d * dot(direction, u.forward);
    float pixelRadius = min(u.radius * 0.5 * size.y / (u.tanHalfFieldOfView * viewDepth), u.largestPixelRadius);
    if (pixelRadius < 1) {  // the radius is under a pixel: nothing near enough to see
        occlusion.write(float4(1, d, 0, 0), q);
        return;
    }
    // The spiral is turned differently in each pixel of a 4 × 4 block (a Bayer ordering, so
    // neighbors differ most), and the blur, wider than the block, averages the 16 turns: an
    // interleaved pattern rather than SAO's hash, whose uneven turns left blotches.
    const uint bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
    float spin = (bayer[(q.y & 3) * 4 + (q.x & 3)] + 0.5) / 16 * 2 * M_PI_F;
    float radius2 = u.radius * u.radius;
    float sum = 0;
    for (int i = 0; i < spiralSamples; i++) {
        float alpha = (i + 0.5) / spiralSamples;
        float angle = alpha * spiralTurns * 2 * M_PI_F + spin;
        int2 s = int2(floor(float2(q) + 0.5 + alpha * pixelRadius * float2(cos(angle), sin(angle))));
        if (s.x < 0 || s.y < 0 || s.x >= int(size.x) || s.y >= int(size.y)) continue;
        float ds = distances.read(uint2(s)).r;
        if (ds == 0) continue;  // background: open
        float3 v = pointAt(s, ds, size, u) - position;
        float vv = dot(v, v);
        float f = max(radius2 - vv, 0.0);
        sum += f * f * f * max((dot(v, normal) - u.bias) / (0.01 * radius2 + vv), 0.0);
    }
    float a = max(0.0, 1 - sum * u.intensity / (radius2 * radius2 * radius2) * (5.0 / spiralSamples));
    occlusion.write(float4(a, d, 0, 0), q);
}

// One direction of a separable blur at half size, over samples on the same surface (within 2%
// of the distance), so occlusion doesn't bleed from a wheel onto the plate behind it.
kernel void blurOcclusion(texture2d<float, access::read> input [[texture(0)]],
                          texture2d<float, access::write> output [[texture(1)]],
                          constant int2 &step [[buffer(0)]],
                          uint2 q [[thread_position_in_grid]]) {
    int width = input.get_width(), height = input.get_height();
    if (int(q.x) >= width || int(q.y) >= height) return;
    float2 center = input.read(q).rg;
    if (center.y == 0) {
        output.write(float4(center, 0, 0), q);
        return;
    }
    float sum = 0, weights = 0;
    for (int k = -4; k <= 4; k++) {
        int2 s = int2(q) + k * step;
        if (s.x < 0 || s.y < 0 || s.x >= width || s.y >= height) continue;
        float2 tap = input.read(uint2(s)).rg;
        float sameSurface = max(0.0, 1 - abs(tap.y - center.y) / (0.02 * center.y));
        float w = exp(-float(k * k) / 8) * sameSurface;  // Gaussian, σ = 2 samples
        sum += w * tap.x;
        weights += w;
    }
    output.write(float4(sum / weights, center.y, 0, 0), q);  // the center always counts
}

// The studio-lit pass with its occlusion: light in the scene's own units, alpha 1 marking a
// covered pixel, as `meshFragment`.
static float4 occludedLight(Fragment in, constant FrameUniforms &frame, constant DrawUniforms &draw,
                            constant float4 *irradianceTerms, texture2d<float> prefiltered,
                            texture2d<float> dfgTable, texture2d<float, access::read> occlusion,
                            float2 targetSize, ShadowInputs shadows) {
    StudioLight light = studioLight(in, frame, draw, irradianceTerms, prefiltered, dfgTable, shadows);
    float3 toCamera = frame.cameraPosition - in.worldPosition;
    float d = length(toCamera);
    // The four half-size samples around this pixel, weighted by nearness and by how close their
    // distance is to this pixel's. Both images span the same view, so a point's place scales by
    // their sizes' ratio (not quite 2 when a side is odd).
    int2 halfSize = int2(occlusion.get_width(), occlusion.get_height());
    float2 h = in.position.xy * float2(halfSize) / targetSize - 0.5;
    int2 base = int2(floor(h));
    float2 f = h - floor(h);
    float sum = 0, weights = 0;
    for (int i = 0; i < 4; i++) {
        int2 offset = int2(i & 1, i >> 1);
        int2 s = clamp(base + offset, int2(0), halfSize - 1);
        float2 tap = occlusion.read(uint2(s)).rg;
        if (tap.y == 0) continue;
        float near = (offset.x ? f.x : 1 - f.x) * (offset.y ? f.y : 1 - f.y) + 1e-3;
        float w = near * max(0.0, 1 - abs(tap.y - d) / (0.02 * d));
        sum += w * tap.x;
        weights += w;
    }
    // No sample on this surface (a part thinner than a half-size pixel): left open.
    float a = weights > 0 ? sum / weights : 1;
    float3 n = normalize(in.normal);
    float NoV = saturate(dot(n, toCamera / d));
    // Lagarde and de Rousiers 2014: a polished surface keeps more of its reflection than its
    // diffuse light when looked at square on; a rough one darkens as its diffuse light does.
    float specularOcclusion = saturate(pow(NoV + a, exp2(-16 * clampedRoughness(filteredRoughness(draw.roughness, n)) - 1)) - 1 + a);
    // The shadow lights' share (with cast shadows) has its own shadows, not this darkening.
    return float4(light.diffuse * a + light.specular * specularOcclusion + light.direct, 1);
}

fragment float4 meshOccludedFragment(Fragment in [[stage_in]],
                                     constant FrameUniforms &frame [[buffer(1)]],
                                     constant DrawUniforms &draw [[buffer(2)]],
                                     constant float4 *irradianceTerms [[buffer(3)]],
                                     texture2d<float> prefiltered [[texture(0)]],
                                     texture2d<float> dfgTable [[texture(1)]],
                                     texture2d<float, access::read> occlusion [[texture(2)]],
                                     constant float2 &targetSize [[buffer(4)]],
                                     constant ShadowUniforms &shadowUniforms [[buffer(6), function_constant(castShadows)]],
                                     constant float4 *lightIrradiance [[buffer(7), function_constant(castShadows)]],
                                     texture2d_array<float> lightPrefiltered [[texture(3), function_constant(castShadows)]],
                                     depth2d_array<float> shadowMaps [[texture(4), function_constant(castShadows)]]) {
    return occludedLight(in, frame, draw, irradianceTerms, prefiltered, dfgTable, occlusion, targetSize,
                         ShadowInputs{&shadowUniforms, lightIrradiance, lightPrefiltered, shadowMaps});
}

// The same, with the motion vectors temporal antialiasing follows (step 7d-1), drawn through
// `surfaceVertex`.
fragment LightWithMotion meshOccludedMotionFragment(SurfaceFragment in [[stage_in]],
                                                    constant FrameUniforms &frame [[buffer(1)]],
                                                    constant DrawUniforms &draw [[buffer(2)]],
                                                    constant float4 *irradianceTerms [[buffer(3)]],
                                                    constant float2 &targetSize [[buffer(4)]],
                                                    constant MotionUniforms &motion [[buffer(5)]],
                                                    texture2d<float> prefiltered [[texture(0)]],
                                                    texture2d<float> dfgTable [[texture(1)]],
                                                    texture2d<float, access::read> occlusion [[texture(2)]],
                                                    constant ShadowUniforms &shadowUniforms [[buffer(6), function_constant(castShadows)]],
                                                    constant float4 *lightIrradiance [[buffer(7), function_constant(castShadows)]],
                                                    texture2d_array<float> lightPrefiltered [[texture(3), function_constant(castShadows)]],
                                                    depth2d_array<float> shadowMaps [[texture(4), function_constant(castShadows)]]) {
    return withMotion(occludedLight(plainFragment(in), frame, draw, irradianceTerms, prefiltered, dfgTable,
                                    occlusion, targetSize, ShadowInputs{&shadowUniforms, lightIrradiance, lightPrefiltered, shadowMaps}), in, motion);
}

#include "LayoutCheck.h"

kernel void layoutOfAmbientOcclusion(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(OcclusionUniforms);
    LAYOUT_FIELD(OcclusionUniforms, cameraPosition);
    LAYOUT_FIELD(OcclusionUniforms, forward);
    LAYOUT_FIELD(OcclusionUniforms, right);
    LAYOUT_FIELD(OcclusionUniforms, up);
    LAYOUT_FIELD(OcclusionUniforms, tanHalfFieldOfView);
    LAYOUT_FIELD(OcclusionUniforms, aspectRatio);
    LAYOUT_FIELD(OcclusionUniforms, radius);
    LAYOUT_FIELD(OcclusionUniforms, bias);
    LAYOUT_FIELD(OcclusionUniforms, intensity);
    LAYOUT_FIELD(OcclusionUniforms, largestPixelRadius);
}

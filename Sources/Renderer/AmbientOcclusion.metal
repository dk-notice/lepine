// Screen-space ambient occlusion for the studio-lit picture: without ray tracing, each pixel is
// darkened by how much of its sky the surfaces the image shows near it hide, so gaps, the plate
// under a wheel and the roots of teeth go dark. Ray tracing in the window kept the GPU busy
// enough to run the fans, so the non-ray-traced picture should look as good as it can.
//
// The estimate is Jimenez, Wu, Pesce and Jarabo's "ground-truth ambient occlusion" (GTAO,
// Activision, 2016; "Practical Real-Time Strategies for Accurate Indirect Occlusion"), laid out
// as Intel's XeGTAO does it (Filip Strugar, 2021, MIT; the technique is followed, no code is
// copied): in a few directions across the screen ("slices") the highest surface on each side of
// the pixel within reach is found, and the cosine-weighted sky between those two horizons is
// integrated exactly. Step 13b-2 replaced McGuire, Mara and Luebke's SAO (2012), which counted
// scattered samples and darkened reflections whichever way they pointed: dark halos on polished
// plates beside a raised part, which ray tracing doesn't show.
//
// The horizons also say whether the mirror direction is open: one more slice, aimed along the
// reflection, gives the share of a narrow cone round it that lies between its two horizons. Polished parts' reflections are darkened by it, so a plate
// keeps a reflection that points past the part beside it and loses one that points into a gap;
// rough parts' by Lagarde and de Rousiers's rule from the visibility (Moving Frostbite to PBR,
// 2014). GTAO's own specular occlusion, a cone round the "bent normal" (the open sky's mean
// direction), was tried first: beside a tall edge its cone tilts away and blackened reflections
// that point straight back at the camera, which nothing can block.
//
// Everything before the lighting is at half size, because occlusion changes slowly across the
// image and memory traffic was the cost (a first version of SAO with full-size layers took 1.2 ms
// more a frame at 4080 × 2422): the scene's distances from the camera are drawn at half size, the
// occlusion is estimated from them (normals rebuilt from neighboring distances) and smoothed by a
// blur that stays on one surface. Then the usual studio-lit pass reads it, choosing among the four
// nearest half-size samples those at its own distance (a joint bilateral upsampling).
#include <metal_stdlib>
#include "MeshShading.h"
#include "Motion.h"
#include "StudioLight.h"
using namespace metal;

// Twin of OcclusionUniforms in ScreenSpaceOcclusion.swift.
struct OcclusionUniforms {
    // The distances pass's own view-projection, inverted (jittered when the frame is), so each
    // pixel's point is rebuilt exactly where it was drawn.
    float4x4 inverseViewProjection;
    float3 cameraPosition;
    float3 forward;            // the camera's axes in the world
    float3 right;
    float3 up;
    float tanHalfFieldOfView;  // vertical
    float radius;              // mm: how far a surface can occlude a point
    float largestPixelRadius;  // the slices' reach in half-size pixels at most
};

// The first pass, at half size: each pixel's distance from the camera (0 where nothing is).
fragment float meshDistanceFragment(Fragment in [[stage_in]], constant FrameUniforms &frame [[buffer(1)]]) {
    return length(in.worldPosition - frame.cameraPosition);
}

// The direction from the camera through a point of an image of `size` pixels.
static float3 viewDirection(float2 position, uint2 size, constant OcclusionUniforms &u) {
    float2 ndc = float2(position.x / size.x * 2 - 1, 1 - position.y / size.y * 2);
    float4 p = u.inverseViewProjection * float4(ndc, 0.5, 1);
    return normalize(p.xyz / p.w - u.cameraPosition);
}

static float3 pointAt(int2 pixel, float distance, uint2 size, constant OcclusionUniforms &u) {
    return u.cameraPosition + distance * viewDirection(float2(pixel) + 0.5, size, u);
}

// The distance at a point of the image between pixel centers, blended from the four pixels round
// it, so a sample lies exactly on its slice: taken from the nearest pixel, a flat surface's
// samples stray off the slice by up to half a pixel and rise above its horizon, shading an open
// floor seen at an angle. At an outline (a pixel of background, or the four more than 2% apart)
// the nearest pixel is taken instead, so no sample floats between a part and what lies behind it.
static float distanceAt(float2 position, texture2d<float> distances, uint2 size) {
    constexpr sampler corners(coord::normalized, filter::nearest, address::clamp_to_zero);
    float2 g = position - 0.5;
    float2 f = g - floor(g);
    // x: (left, lower), y: (right, lower), z: (right, upper), w: (left, upper), image y down.
    float4 t = distances.gather(corners, (floor(g) + 1) / float2(size));
    float low = min(min(t.x, t.y), min(t.z, t.w)), high = max(max(t.x, t.y), max(t.z, t.w));
    if (low == 0 || high - low > 0.02 * low) {
        float upper = f.x < 0.5 ? t.w : t.z, lower = f.x < 0.5 ? t.x : t.y;
        return f.y < 0.5 ? upper : lower;
    }
    return mix(mix(t.w, t.z, f.x), mix(t.x, t.y, f.x), f.y);
}

// The step from `p` towards its neighbor on the side whose distance is closer to its own, so a
// pixel at a part's outline takes its slope from its own part, not the one behind it.
static float3 slope(int2 pixel, int2 axis, float3 p, float d, texture2d<float> distances,
                    uint2 size, constant OcclusionUniforms &u) {
    int2 a = pixel + axis, b = pixel - axis;
    // A neighbor counts if it is inside the image and shows something.
    float da = all(a < int2(size)) ? distances.read(uint2(a)).r : 0;
    float db = all(b >= 0) ? distances.read(uint2(b)).r : 0;
    if (da != 0 && (db == 0 || abs(da - d) <= abs(db - d))) return pointAt(a, da, size, u) - p;
    if (db != 0) return p - pointAt(b, db, size, u);
    return 0;
}

constant int sliceCount = 2;     // directions per pixel; the 4 × 4 block turns them 16 ways
constant int stepsPerSide = 6;   // samples along each side of a slice
// The half-angle of the cone round the reflection whose open share darkens polished parts: about
// 6°, so a reflection fades over a few degrees as it passes a horizon rather than switching.
constant float mirrorCone = 0.1;

// One slice: the plane through the camera ray and a direction across the image, and in it the
// highest surface on each side, as angles from the camera ray.
struct Slice {
    float3 direction;        // in the world, square to the camera ray
    float n;                 // the normal's angle from the camera ray within the slice
    float cosNormal;
    float projectedLength;   // how much of the normal lies in the slice
    float h0, h1;            // the horizons: h0 along `screen`, h1 against it (negative)
};

static Slice traceSlice(float2 screen, uint2 q, float3 position, float3 toCamera, float3 normal,
                        float pixelRadius, float jitter, texture2d<float> distances, uint2 size,
                        constant OcclusionUniforms &u) {
    Slice slice;
    // A point along `screen` from the pixel is in the plane through the camera, the pixel's
    // point and the image-plane direction `along` (image y points down).
    float3 along = u.right * screen.x - u.up * screen.y;
    slice.direction = normalize(along - dot(along, toCamera) * toCamera);
    float3 axis = normalize(cross(slice.direction, toCamera));
    float3 projectedNormal = normal - axis * dot(normal, axis);
    slice.projectedLength = length(projectedNormal);
    slice.cosNormal = saturate(dot(projectedNormal, toCamera) / max(slice.projectedLength, 1e-6));
    slice.n = sign(dot(slice.direction, projectedNormal)) * acos(slice.cosNormal);
    // A sample's weight falls from 1 to 0 over the last 30% of the reach (XeGTAO's falloff, which
    // spans 60%: that much left the floor beside a wall too light against ray tracing), so a
    // part entering the reach doesn't switch the shade on at once.
    float falloffFrom = u.radius * 0.7, falloffRange = u.radius * 0.3;
    // Horizons start at the surface's own tangent plane, as cosines of their angle from the
    // camera ray.
    float lowCos0 = cos(slice.n + M_PI_2_F), lowCos1 = cos(slice.n - M_PI_2_F);
    float horizonCos0 = lowCos0, horizonCos1 = lowCos1;
    for (int i = 0; i < stepsPerSide; i++) {
        // Samples crowd the center (a square law, as XeGTAO): near parts shade most.
        float t = (i + jitter) / stepsPerSide;
        float2 offset = screen * max(t * t * pixelRadius, float(i + 1));
        for (int side = 0; side < 2; side++) {
            float2 s = float2(q) + 0.5 + (side == 0 ? offset : -offset);
            float ds = distanceAt(s, distances, size);
            if (ds == 0) continue;  // background, or outside the image: open
            float3 v = u.cameraPosition + ds * viewDirection(s, size, u) - position;
            float length = metal::length(v);
            float weight = saturate((falloffFrom + falloffRange - length) / falloffRange);
            float low = side == 0 ? lowCos0 : lowCos1;
            float sampleCos = mix(low, dot(v / length, toCamera), weight);
            if (side == 0) horizonCos0 = max(horizonCos0, sampleCos);
            else horizonCos1 = max(horizonCos1, sampleCos);
        }
    }
    // Kept within the hemisphere round the normal. A dot product of unit vectors can round past
    // 1, and acos of it isn't a number.
    slice.h0 = slice.n + clamp(acos(clamp(horizonCos0, -1.0, 1.0)) - slice.n, -M_PI_2_F, M_PI_2_F);
    slice.h1 = slice.n + clamp(-acos(clamp(horizonCos1, -1.0, 1.0)) - slice.n, -M_PI_2_F, M_PI_2_F);
    return slice;
}

// Writes (visibility, distance, mirror visibility) at half size; distance 0 is the background.
// Visibility is the share of the cosine-weighted sky left open, mirror visibility the share of a
// narrow cone round the reflection: both 1 in the open.
kernel void estimateOcclusion(texture2d<float> distances [[texture(0)]],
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
    float3 toCamera = -direction;
    float3 normal = cross(slope(int2(q), int2(0, 1), position, d, distances, size, u),
                          slope(int2(q), int2(1, 0), position, d, distances, size, u));
    // A lone pixel has no slope: taken as facing the camera.
    normal = length_squared(normal) > 0 ? normalize(normal) : toCamera;
    if (dot(normal, toCamera) < 0) normal = -normal;
    float viewDepth = d * dot(direction, u.forward);
    float pixelRadius = min(u.radius * 0.5 * size.y / (u.tanHalfFieldOfView * viewDepth), u.largestPixelRadius);
    if (pixelRadius < 1) {  // the radius is under a pixel: nothing near enough to see
        occlusion.write(float4(1, d, 1, 0), q);
        return;
    }
    // The slices are turned differently in each pixel of a 4 × 4 block (a Bayer ordering, so
    // neighbors differ most), and the steps start at a different offset by a second ordering;
    // the blur, wider than the block, averages them.
    const uint bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
    uint cell = (q.y & 3) * 4 + (q.x & 3);
    float spin = (bayer[cell] + 0.5) / 16;
    float jitter = (bayer[15 - cell] + 0.5) / 16;
    float visibility = 0, open = 0;
    for (int i = 0; i < sliceCount; i++) {
        float phi = (i + spin) / sliceCount * M_PI_F;
        Slice slice = traceSlice(float2(cos(phi), sin(phi)), q, position, toCamera, normal, pixelRadius,
                                 jitter, distances, size, u);
        if (slice.projectedLength < 1e-4) continue;
        float n = slice.n, sinN = sin(n);
        // GTAO's integral of the cosine-weighted sky between the horizons (Jimenez et al., eq. 10).
        float arc0 = (slice.cosNormal + 2 * slice.h0 * sinN - cos(2 * slice.h0 - n)) / 4;
        float arc1 = (slice.cosNormal + 2 * slice.h1 * sinN - cos(2 * slice.h1 - n)) / 4;
        visibility += slice.projectedLength * (arc0 + arc1);
        // The same with nothing in the way (horizons at n ± π/2).
        open += slice.projectedLength * (slice.cosNormal + n * sinN);
    }
    // Two slices of an open surface seen at an angle give a little more or less than 1: the
    // integral is exact only over all directions. Divided by what these two slices give with
    // nothing in the way, so an open surface is exactly 1 in every pixel, rather than only
    // after the blur (whose ripple, clamped at 1, shaded an open floor 1 to 5%).
    visibility = open > 0 ? saturate(visibility / open) : 1;

    // One more slice, aimed along the reflection's own direction across the image, so the
    // reflection lies in it: the share of its cone between that slice's horizons. Slices in other
    // directions see only a projection of it, which shaded an open mirror floor seen at an angle.
    float3 reflected = reflect(-toCamera, normal);
    float3 v = position - u.cameraPosition;
    float vf = dot(v, u.forward);
    // The image direction of a step from the point along the reflection (the projection's
    // derivative; image y points down).
    float2 screen = float2(dot(reflected, u.right) * vf - dot(v, u.right) * dot(reflected, u.forward),
                           -(dot(reflected, u.up) * vf - dot(v, u.up) * dot(reflected, u.forward)));
    float mirror = 1;
    if (length_squared(screen) > 1e-8) {  // otherwise the reflection is the camera ray: open
        Slice slice = traceSlice(normalize(screen), q, position, toCamera, normal, pixelRadius, jitter,
                                 distances, size, u);
        float r = acos(saturate(dot(reflected, toCamera)));  // on side 0 by construction
        mirror = saturate((min(r + mirrorCone, slice.h0) - max(r - mirrorCone, slice.h1)) / (2 * mirrorCone));
    }
    occlusion.write(float4(visibility, d, mirror, 0), q);
}

// One direction of a separable blur at half size, over samples on the same surface (within 2%
// of the distance), so occlusion doesn't bleed from a wheel onto the plate behind it.
kernel void blurOcclusion(texture2d<float, access::read> input [[texture(0)]],
                          texture2d<float, access::write> output [[texture(1)]],
                          constant int2 &step [[buffer(0)]],
                          uint2 q [[thread_position_in_grid]]) {
    int width = input.get_width(), height = input.get_height();
    if (int(q.x) >= width || int(q.y) >= height) return;
    float4 center = input.read(q);
    if (center.y == 0) {
        output.write(center, q);
        return;
    }
    float2 sum = 0;
    float weights = 0;
    for (int k = -4; k <= 4; k++) {
        int2 s = int2(q) + k * step;
        if (s.x < 0 || s.y < 0 || s.x >= width || s.y >= height) continue;
        float4 tap = input.read(uint2(s));
        float sameSurface = max(0.0, 1 - abs(tap.y - center.y) / (0.02 * center.y));
        float w = exp(-float(k * k) / 8) * sameSurface;  // Gaussian, σ = 2 samples
        sum += w * tap.xz;
        weights += w;
    }
    // The center always counts.
    output.write(float4(sum.x / weights, center.y, sum.y / weights, 0), q);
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
    float3 n = normalize(in.normal);
    // The four half-size samples around this pixel, weighted by nearness and by how close their
    // distance is to this pixel's. Both images span the same view, so a point's place scales by
    // their sizes' ratio (not quite 2 when a side is odd).
    int2 halfSize = int2(occlusion.get_width(), occlusion.get_height());
    float2 h = in.position.xy * float2(halfSize) / targetSize - 0.5;
    int2 base = int2(floor(h));
    float2 f = h - floor(h);
    float2 sum = 0;
    float weights = 0;
    for (int i = 0; i < 4; i++) {
        int2 offset = int2(i & 1, i >> 1);
        int2 s = clamp(base + offset, int2(0), halfSize - 1);
        float4 tap = occlusion.read(uint2(s));
        if (tap.y == 0) continue;
        float near = (offset.x ? f.x : 1 - f.x) * (offset.y ? f.y : 1 - f.y) + 1e-3;
        float w = near * max(0.0, 1 - abs(tap.y - d) / (0.02 * d));
        sum += w * tap.xz;
        weights += w;
    }
    // No sample on this surface (a part thinner than a half-size pixel): left open.
    float a = weights > 0 ? sum.x / weights : 1;
    float mirror = weights > 0 ? sum.y / weights : 1;
    float NoV = saturate(dot(n, toCamera / d));
    float roughness = clampedRoughness(filteredRoughness(draw.roughness, n));
    // Lagarde and de Rousiers 2014: a rough surface's reflection darkens about as its diffuse
    // light does, keeping more when seen square on. A polished one (roughness 0.2 and under) takes
    // the open share of its mirror direction instead; between 0.2 and 0.6, a blend.
    float rough = saturate(pow(NoV + a, exp2(-16 * roughness - 1)) - 1 + a);
    float specular = mix(mirror, rough, saturate((roughness - 0.2) / 0.4));
    // The shadow lights' share (with cast shadows) has its own shadows, not this darkening.
    return float4(light.diffuse * a + light.specular * specular + light.direct, 1);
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
    LAYOUT_FIELD(OcclusionUniforms, inverseViewProjection);
    LAYOUT_FIELD(OcclusionUniforms, cameraPosition);
    LAYOUT_FIELD(OcclusionUniforms, forward);
    LAYOUT_FIELD(OcclusionUniforms, right);
    LAYOUT_FIELD(OcclusionUniforms, up);
    LAYOUT_FIELD(OcclusionUniforms, tanHalfFieldOfView);
    LAYOUT_FIELD(OcclusionUniforms, radius);
    LAYOUT_FIELD(OcclusionUniforms, largestPixelRadius);
}

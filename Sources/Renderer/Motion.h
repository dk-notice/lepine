// Motion vectors: where each pixel's point was a frame ago, in pixels. The ray-traced surface pass
// writes them for the denoisers (step 7b-2) and the studio-lit passes for temporal antialiasing
// (step 7d-1); all of them draw through `surfaceVertex` (RayTracing.metal).
#pragma once
#include <metal_stdlib>
#include "MeshShading.h"

// Where the point was a frame ago. Stills pass the current frame's matrices as the previous ones,
// so their motion is zero.
struct MotionUniforms {
    metal::float4x4 viewProjection;          // this frame's, without the camera's jitter
    metal::float4x4 previousViewProjection;  // last frame's, without its jitter
    metal::float4x4 previousModel;           // this mesh's transform last frame
    metal::float2 targetSize;                // pixels
};

// A `Fragment` with the point's unjittered clip positions now and a frame ago.
struct SurfaceFragment {
    float4 position [[position]];
    metal::float3 worldPosition;
    metal::float3 normal;
    metal::float3 objectPosition;
    metal::float3 objectNormal;
    float4 clip;          // unjittered, this frame
    float4 previousClip;  // unjittered, last frame
};

// The plain fragment inside a `SurfaceFragment`, for the shading that `Fragment` feeds.
static inline Fragment plainFragment(SurfaceFragment in) {
    Fragment f;
    f.position = in.position;
    f.worldPosition = in.worldPosition;
    f.normal = in.normal;
    f.objectPosition = in.objectPosition;
    f.objectNormal = in.objectNormal;
    return f;
}

// Clip space to pixels, (0, 0) at the top left as MetalFX expects.
static inline metal::float2 pixelFromClip(float4 clip, metal::float2 size) {
    metal::float2 ndc = clip.xy / clip.w;
    return metal::float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5) * size;
}

// Pixels from where the point is now to where it was a frame ago.
static inline metal::float2 motionVector(SurfaceFragment in, metal::float2 targetSize) {
    return pixelFromClip(in.previousClip, targetSize) - pixelFromClip(in.clip, targetSize);
}

// The light of a studio-lit pass with its motion, for temporal antialiasing: `light` as the plain
// pass writes it, and the view depth now and a frame ago (clip w is the distance along the view),
// laid out as the ray-traced surface pass's `depths`.
struct LightWithMotion {
    float4 light [[color(0)]];
    metal::float2 motion [[color(1)]];
    metal::float2 depths [[color(2)]];
};

static inline LightWithMotion withMotion(float4 light, SurfaceFragment in, constant MotionUniforms &motion) {
    LightWithMotion out;
    out.light = light;
    out.motion = motionVector(in, motion.targetSize);
    out.depths = metal::float2(in.clip.w, in.previousClip.w);
    return out;
}

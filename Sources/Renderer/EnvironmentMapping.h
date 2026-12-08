// Where a world direction lands in the equirectangular studio image, shared by the prefiltering
// (Environment.metal) and the shading (Shaders.metal and RayTracing.metal), which must agree exactly.
//
// The image's top row is straight up, +Y (towards 12 o'clock, the camera's "up"); its middle row
// the horizon. Longitude runs across from −Z; turning the studio (about +Y, then about +Z for the
// moving light) is done by the caller (`inStudio` in MeshShading.h).
#pragma once
#include <metal_stdlib>

static inline float2 equirectFromDirection(metal::float3 d) {
    float u = 0.5 + metal::atan2(d.x, -d.z) / (2 * M_PI_F);
    float v = metal::acos(metal::clamp(d.y, -1.0f, 1.0f)) / M_PI_F;
    return float2(u, v);
}

static inline metal::float3 directionFromEquirect(float2 uv) {
    float phi = (uv.x - 0.5) * 2 * M_PI_F;
    float theta = uv.y * M_PI_F;
    return metal::float3(metal::sin(theta) * metal::sin(phi), metal::cos(theta),
                         -metal::sin(theta) * metal::cos(phi));
}

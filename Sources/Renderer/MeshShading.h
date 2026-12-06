// What the studio-lit shading (Shaders.metal) and the ray-traced lighting (RayTracing.metal) share:
// the mesh vertex layout, the per-frame and per-draw uniforms, and Filament's material rules
// (google.github.io/filament/Filament.md.html, "Parameterization").
//
// The structs must match their Swift twins in FrameRenderer.swift field for field (float3 takes
// 16 bytes on both sides).
#pragma once
#include <metal_stdlib>

struct MeshVertex {
    metal::packed_float3 position;
    metal::packed_float3 normal;
};

struct FrameUniforms {
    metal::float4x4 viewProjection;
    metal::float3 cameraPosition;
    float environmentTurn;   // radians the studio is turned about +Y
    float prefilteredLevels; // mip levels in the blurred environment
};

struct DrawUniforms {
    metal::float4x4 model;   // rotation and translation only, so it also turns normals
    metal::float3 baseColor; // linear RGB
    float metallic;
    float roughness;         // perceptual
    float reflectance;
};

struct Fragment {
    float4 position [[position]];
    metal::float3 worldPosition;
    metal::float3 normal;
};

// A world direction in the studio's own frame (the studio turned by `turn` about +Y).
static inline metal::float3 inStudio(metal::float3 d, float turn) {
    float c = metal::cos(turn), s = metal::sin(turn);
    return metal::float3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

// The diffuse light from the studio for a surface facing n, over π (StudioEnvironment.irradianceTerms).
static inline metal::float3 irradiance(metal::float3 n, constant float4 *t) {
    return metal::max(t[0].rgb + t[1].rgb * n.y + t[2].rgb * n.z + t[3].rgb * n.x
               + t[4].rgb * (n.x * n.y) + t[5].rgb * (n.y * n.z) + t[6].rgb * (3 * n.z * n.z - 1)
               + t[7].rgb * (n.x * n.z) + t[8].rgb * (n.x * n.x - n.y * n.y), 0.0);
}

// Filament's limit: below it a GGX highlight is too small to sample.
static inline float clampedRoughness(float perceptual) {
    return metal::clamp(perceptual, 0.045, 1.0);
}

// Reflectance at normal incidence: from `reflectance` for a non-metal, the base color for a metal.
static inline metal::float3 specularColor(metal::float3 baseColor, float metallic, float reflectance) {
    return 0.16 * reflectance * reflectance * (1 - metallic) + baseColor * metallic;
}

// The diffuse color: none for a metal.
static inline metal::float3 diffuseColor(metal::float3 baseColor, float metallic) {
    return (1 - metallic) * baseColor;
}


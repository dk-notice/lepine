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
    float anisotropy;        // 0 ... 1: how far the finish's grooves stretch its reflections
    uint finish;             // a Finish below
    metal::float2 finishCenter; // circular graining's center, in the part's own frame
};

struct Fragment {
    float4 position [[position]];
    metal::float3 worldPosition;
    metal::float3 normal;
    metal::float3 objectPosition; // in the part's own frame, where its finish is laid out
    metal::float3 objectNormal;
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

// --- Finishes (step 7c-1) ----------------------------------------------------------------------
//
// A machined finish is a pattern of fine grooves on a part's flat faces. The grooves are far too
// fine to model; what they do to the light is stretch reflections across them (anisotropy), and
// the pattern shows because the grooves' direction changes from place to place. So a finish is
// worked out here, per pixel, as the grooves' direction at that point, from its position in the
// part's own frame (where the flat faces lie in x, y): no textures, so it stays sharp at any zoom.
// Sizes were chosen by eye from photographs of decorated movements: no measured source was found.

// Twins of Material.Finish's GPU codes (Material.swift).
enum Finish : uint {
    finishPlain = 0,
    finishCotesDeGeneve = 1,
    finishPerlage = 2,
    finishCircularGraining = 3,
};

// The grooves at a point of a finished surface: their direction (world, along the surface) and
// how strongly they stretch reflections (0: not at all, a plain surface).
struct Brushing {
    metal::float3 grooves;
    float anisotropy;
};

// Côtes de Genève: parallel stripes, each cut by a turning abrasive disc moved along it, so its
// grooves are arcs of the disc's rim crossing the stripe. A point a distance u from its stripe's
// middle lies on the arc of a disc centered sqrt(R² − u²) behind it along the stripe; the groove
// is that arc's tangent. Across a stripe the grooves turn, so each stripe catches the light
// differently along its width. In the main plate's frame, so the stripes run on unbroken from
// one bridge to the next, as on a real movement.
static inline metal::float2 cotesDeGeneveGrooves(metal::float2 p) {
    const float width = 2.0;        // mm a stripe
    const float discRadius = 1.25;  // mm, a little over half the width
    const metal::float2 along = metal::normalize(metal::float2(1.0, 0.45));
    metal::float2 across = metal::float2(-along.y, along.x);
    float stripes = metal::dot(p, across) / width;
    float u = (stripes - metal::floor(stripes) - 0.5) * width;
    metal::float2 fromDisc = u * across + metal::sqrt(discRadius * discRadius - u * u) * along;
    return metal::float2(-fromDisc.y, fromDisc.x) / discRadius;
}

// Perlage: overlapping spots in rows, each ground by a small turning tool, so its grooves are
// circles round its center. Spots are made row after row, left to right, each covering the ones
// before, so a point's grooves are those of the last spot to cover it. `strength` fades to none at
// a spot's very center, where the circles are too small to have a direction.
static inline metal::float2 perlageGrooves(metal::float2 p, thread float &strength) {
    const float spacing = 0.7;  // mm between spot centers
    const float radius = 0.6;   // mm: over spacing / √2, so every point is covered
    metal::int2 cell = metal::int2(metal::floor(p / spacing + 0.5));
    metal::float2 fromCenter = 0;
    bool found = false;
    for (int dy = 1; dy >= -1 && !found; dy--) {      // later rows first
        for (int dx = 1; dx >= -1 && !found; dx--) {  // later spots in a row first
            metal::float2 d = p - metal::float2(cell + metal::int2(dx, dy)) * spacing;
            if (metal::length(d) < radius) { fromCenter = d; found = true; }
        }
    }
    float r = metal::length(fromCenter);
    strength = metal::smoothstep(0.0, 0.1, r);
    return r > 0 ? metal::float2(-fromCenter.y, fromCenter.x) / r : metal::float2(1, 0);
}

// Circular graining: grooves in circles round the wheel's center (`center`), so a highlight
// stands out along a radius and turns with the wheel. Fades out near the center.
static inline metal::float2 circularGrooves(metal::float2 p, metal::float2 center, thread float &strength) {
    metal::float2 d = p - center;
    float r = metal::length(d);
    strength = metal::smoothstep(0.0, 0.3, r);
    return r > 0 ? metal::float2(-d.y, d.x) / r : metal::float2(1, 0);
}

// The grooves at a point, from its place on the part (`objectPosition`, `objectNormal` in the
// part's frame) and the part's transform; `n` is the world normal. Only flat faces (normal along
// the part's z) are finished: sides and edges stay plain.
static inline Brushing brushing(uint finish, float anisotropy, metal::float2 center,
                                metal::float3 objectPosition, metal::float3 objectNormal,
                                metal::float4x4 model, metal::float3 n) {
    Brushing b = { metal::float3(0), 0 };
    if (finish == finishPlain || anisotropy <= 0
        || metal::abs(objectNormal.z) < 0.99 * metal::length(objectNormal)) return b;
    float strength = 1;
    metal::float2 g;
    switch (finish) {
        case finishCotesDeGeneve: g = cotesDeGeneveGrooves(objectPosition.xy); break;
        case finishPerlage: g = perlageGrooves(objectPosition.xy, strength); break;
        default: g = circularGrooves(objectPosition.xy, center, strength); break;
    }
    metal::float3 world = (model * metal::float4(g, 0, 0)).xyz;
    world -= n * metal::dot(world, n);
    float length = metal::length(world);
    if (length < 1e-4) return b;
    b.grooves = world / length;
    b.anisotropy = anisotropy * strength;
    return b;
}

// The direction the studio is read along for the specular part. A plain surface: the mirror
// direction. A grooved one: Filament's bent normal for anisotropic image-based light
// (google.github.io/filament/Filament.md.html, "Anisotropic specular BRDF", after McAuley's
// approximation): the normal tilted across the grooves towards the viewer, so the reflection
// slides along the stretched lobe.
static inline metal::float3 specularDirection(metal::float3 n, metal::float3 v, Brushing b, float roughness) {
    if (b.anisotropy <= 0) return metal::reflect(-v, n);
    metal::float3 anisotropicTangent = metal::cross(b.grooves, v);
    metal::float3 anisotropicNormal = metal::cross(anisotropicTangent, b.grooves);
    float bend = b.anisotropy * metal::saturate(5 * roughness);
    metal::float3 bent = metal::normalize(metal::mix(n, anisotropicNormal, bend));
    return metal::reflect(-v, bent);
}

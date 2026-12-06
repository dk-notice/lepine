// Shaders for drawing meshes (step 7a): physically based materials lit by the studio
// environment, drawn into a high-range image, then tone-mapped to the screen.
//
// The materials follow Filament's standard model (google.github.io/filament/Filament.md.html):
// base color, metallic, roughness and reflectance; the light is image-based only, the
// environment prefiltered by Environment.metal.
//
// The structs below must match their Swift twins in FrameRenderer.swift field for field (float3
// takes 16 bytes on both sides).
#include <metal_stdlib>
#include "EnvironmentMapping.h"
using namespace metal;

struct MeshVertex {
    packed_float3 position;
    packed_float3 normal;
};

struct FrameUniforms {
    float4x4 viewProjection;
    float3 cameraPosition;
    float environmentTurn;   // radians the studio is turned about +Y
    float prefilteredLevels; // mip levels in the blurred environment
};

struct DrawUniforms {
    float4x4 model;          // rotation and translation only, so it also turns normals
    float3 baseColor;        // linear RGB
    float metallic;
    float roughness;         // perceptual
    float reflectance;
};

struct Fragment {
    float4 position [[position]];
    float3 worldPosition;
    float3 normal;
};

vertex Fragment meshVertex(uint id [[vertex_id]],
                           const device MeshVertex *vertices [[buffer(0)]],
                           constant FrameUniforms &frame [[buffer(1)]],
                           constant DrawUniforms &draw [[buffer(2)]]) {
    MeshVertex v = vertices[id];
    float4 world = draw.model * float4(float3(v.position), 1);
    Fragment out;
    out.position = frame.viewProjection * world;
    out.worldPosition = world.xyz;
    out.normal = (draw.model * float4(float3(v.normal), 0)).xyz;
    return out;
}

// A world direction in the studio's own frame (the studio turned by `turn` about +Y).
static float3 inStudio(float3 d, float turn) {
    float c = cos(turn), s = sin(turn);
    return float3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

// The diffuse light from the studio for a surface facing n, over π (StudioEnvironment.irradianceTerms).
static float3 irradiance(float3 n, constant float4 *t) {
    return max(t[0].rgb + t[1].rgb * n.y + t[2].rgb * n.z + t[3].rgb * n.x
               + t[4].rgb * (n.x * n.y) + t[5].rgb * (n.y * n.z) + t[6].rgb * (3 * n.z * n.z - 1)
               + t[7].rgb * (n.x * n.z) + t[8].rgb * (n.x * n.x - n.y * n.y), 0.0);
}

// Light in the scene's own units; alpha 1 marks a covered pixel for the tone-mapping pass.
fragment float4 meshFragment(Fragment in [[stage_in]],
                             constant FrameUniforms &frame [[buffer(1)]],
                             constant DrawUniforms &draw [[buffer(2)]],
                             constant float4 *irradianceTerms [[buffer(3)]],
                             texture2d<float> prefiltered [[texture(0)]],
                             texture2d<float> dfgTable [[texture(1)]]) {
    constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    float3 n = normalize(in.normal);
    float3 v = normalize(frame.cameraPosition - in.worldPosition);
    float NoV = max(dot(n, v), 1e-4);
    float3 r = reflect(-v, n);

    // Filament's limit: below it a GGX highlight is too small to sample.
    float roughness = clamp(draw.roughness, 0.045, 1.0);
    float3 f0 = 0.16 * draw.reflectance * draw.reflectance * (1 - draw.metallic) + draw.baseColor * draw.metallic;
    float3 diffuseColor = (1 - draw.metallic) * draw.baseColor;

    // Split-sum specular with Filament's energy compensation for light scattered more than once
    // among the microfacets, which keeps rough metals from going dark.
    float2 dfg = dfgTable.sample(table, float2(NoV, roughness)).xy;
    float3 reflected = mix(dfg.xxx, dfg.yyy, f0);
    float3 energyCompensation = 1 + f0 * (1 / dfg.y - 1);
    float lod = roughness * (frame.prefilteredLevels - 1);
    float3 specular = reflected * energyCompensation
        * prefiltered.sample(environment, equirectFromDirection(inStudio(r, frame.environmentTurn)), level(lod)).rgb;
    float3 diffuse = diffuseColor * (1 - reflected) * irradiance(inStudio(n, frame.environmentTurn), irradianceTerms);
    return float4(diffuse + specular, 1);
}

// The tone-mapping pass: one triangle covering the screen.
struct ScreenFragment {
    float4 position [[position]];
};

vertex ScreenFragment screenVertex(uint id [[vertex_id]]) {
    float2 corner = float2((id << 1) & 2, id & 2);
    ScreenFragment out;
    out.position = float4(corner * 2 - 1, 0, 1);
    return out;
}

struct ToneUniforms {
    float exposure;
    float3 background;      // linear RGB, written unchanged where nothing was drawn
};

// Khronos PBR Neutral tone mapping (Khronos 3D Commerce, 2024): colors below about 0.76 pass
// unchanged, so base colors read as authored, and brighter ones roll off towards white instead
// of clipping.
static float3 pbrNeutral(float3 color) {
    const float startCompression = 0.8 - 0.04;
    const float desaturation = 0.15;
    float x = min(color.r, min(color.g, color.b));
    float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
    color -= offset;
    float peak = max(color.r, max(color.g, color.b));
    if (peak < startCompression) return color;
    const float d = 1 - startCompression;
    float newPeak = 1 - d * d / (peak + d - startCompression);
    color *= newPeak / peak;
    float g = 1 - 1 / (desaturation * (peak - newPeak) + 1);
    return mix(color, float3(newPeak), g);
}

fragment float4 toneMapFragment(ScreenFragment in [[stage_in]],
                                texture2d<float, access::read> scene [[texture(0)]],
                                constant ToneUniforms &tone [[buffer(0)]]) {
    float4 light = scene.read(uint2(in.position.xy));
    if (light.a == 0) return float4(tone.background, 1);
    return float4(pbrNeutral(light.rgb * tone.exposure), 1);
}

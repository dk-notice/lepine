// Shaders for drawing meshes (step 7a): physically based materials lit by the studio
// environment, drawn into a high-range image, then tone-mapped to the screen.
//
// The materials follow Filament's standard model (google.github.io/filament/Filament.md.html):
// base color, metallic, roughness and reflectance; the light is image-based only, the
// environment prefiltered by Environment.metal.
//
// The structs and material rules are in MeshShading.h, shared with RayTracing.metal; the studio
// light itself in StudioLight.h, shared with AmbientOcclusion.metal.
#include <metal_stdlib>
#include "EnvironmentMapping.h"
#include "MeshShading.h"
#include "DepthOfField.h"
#include "Motion.h"
#include "StudioLight.h"
using namespace metal;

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
    out.objectPosition = float3(v.position);
    out.objectNormal = float3(v.normal);
    return out;
}

// Light in the scene's own units; alpha 1 marks a covered pixel for the tone-mapping pass.
fragment float4 meshFragment(Fragment in [[stage_in]],
                             constant FrameUniforms &frame [[buffer(1)]],
                             constant DrawUniforms &draw [[buffer(2)]],
                             constant float4 *irradianceTerms [[buffer(3)]],
                             constant ShadowUniforms &shadowUniforms [[buffer(6), function_constant(castShadows)]],
                             constant float4 *lightIrradiance [[buffer(7), function_constant(castShadows)]],
                             texture2d_array<float> lightPrefiltered [[texture(3), function_constant(castShadows)]],
                             depth2d_array<float> shadowMaps [[texture(4), function_constant(castShadows)]],
                             texture2d<float> prefiltered [[texture(0)]],
                             texture2d<float> dfgTable [[texture(1)]]) {
    StudioLight light = studioLight(in, frame, draw, irradianceTerms, prefiltered, dfgTable,
                                    ShadowInputs{&shadowUniforms, lightIrradiance, lightPrefiltered, shadowMaps});
    return float4(light.diffuse + light.specular + light.direct, 1);
}

// The same, with the motion vectors temporal antialiasing follows (step 7d-1), drawn through
// `surfaceVertex`.
fragment LightWithMotion meshMotionFragment(SurfaceFragment in [[stage_in]],
                                            constant FrameUniforms &frame [[buffer(1)]],
                                            constant DrawUniforms &draw [[buffer(2)]],
                                            constant float4 *irradianceTerms [[buffer(3)]],
                                            constant MotionUniforms &motion [[buffer(5)]],
                                            constant ShadowUniforms &shadowUniforms [[buffer(6), function_constant(castShadows)]],
                                            constant float4 *lightIrradiance [[buffer(7), function_constant(castShadows)]],
                                            texture2d_array<float> lightPrefiltered [[texture(3), function_constant(castShadows)]],
                                            depth2d_array<float> shadowMaps [[texture(4), function_constant(castShadows)]],
                                            texture2d<float> prefiltered [[texture(0)]],
                                            texture2d<float> dfgTable [[texture(1)]]) {
    StudioLight light = studioLight(plainFragment(in), frame, draw, irradianceTerms, prefiltered, dfgTable,
                                    ShadowInputs{&shadowUniforms, lightIrradiance, lightPrefiltered, shadowMaps});
    return withMotion(float4(light.diffuse + light.specular + light.direct, 1), in, motion);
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
    uint carriesBackground; // nonzero: the image carries its own background (MetalFX's or the
                            // antialiasing's output, which blend it into the edges)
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
    if (light.a == 0 && !tone.carriesBackground) return float4(tone.background, 1);
    // The ray-traced estimate subtracts blocked light and can dip just below zero in one pixel.
    return float4(pbrNeutral(max(light.rgb, 0.0) * tone.exposure), 1);
}

// The tone mapping with depth of field (step 7d-2): each pixel's light blended with the blurred
// light first (`composedLight`, DepthOfField.h). The result has the background in it.
fragment float4 toneMapDepthOfFieldFragment(ScreenFragment in [[stage_in]],
                                            texture2d<float, access::read> scene [[texture(0)]],
                                            texture2d<float, access::read> depths [[texture(1)]],
                                            texture2d<float, access::read> halved [[texture(2)]],
                                            texture2d<float, access::read> blurred [[texture(3)]],
                                            constant ToneUniforms &tone [[buffer(0)]],
                                            constant DepthOfFieldUniforms &lens [[buffer(1)]]) {
    float3 light = composedLight(scene, depths, halved, blurred, lens, uint2(in.position.xy));
    return float4(pbrNeutral(light * tone.exposure), 1);
}

#include "LayoutCheck.h"

// Also the constants MeshShading.h copies from Swift: the steel under a film (its bits), then
// the finish codes.
kernel void layoutOfShaders(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(MeshVertex);
    LAYOUT_FIELD(MeshVertex, position);
    LAYOUT_FIELD(MeshVertex, normal);
    LAYOUT_SIZE(FrameUniforms);
    LAYOUT_FIELD(FrameUniforms, viewProjection);
    LAYOUT_FIELD(FrameUniforms, cameraPosition);
    LAYOUT_FIELD(FrameUniforms, environmentTurn);
    LAYOUT_FIELD(FrameUniforms, lightTurn);
    LAYOUT_FIELD(FrameUniforms, prefilteredLevels);
    LAYOUT_SIZE(DrawUniforms);
    LAYOUT_FIELD(DrawUniforms, model);
    LAYOUT_FIELD(DrawUniforms, baseColor);
    LAYOUT_FIELD(DrawUniforms, metallic);
    LAYOUT_FIELD(DrawUniforms, roughness);
    LAYOUT_FIELD(DrawUniforms, reflectance);
    LAYOUT_FIELD(DrawUniforms, anisotropy);
    LAYOUT_FIELD(DrawUniforms, finish);
    LAYOUT_FIELD(DrawUniforms, filmThickness);
    LAYOUT_FIELD(DrawUniforms, finishCenter);
    LAYOUT_FIELD(DrawUniforms, absorption);
    LAYOUT_FIELD(DrawUniforms, fluorescence);
    LAYOUT_SIZE(ToneUniforms);
    LAYOUT_FIELD(ToneUniforms, exposure);
    LAYOUT_FIELD(ToneUniforms, background);
    LAYOUT_FIELD(ToneUniforms, carriesBackground);
    LAYOUT_SIZE(DepthOfFieldUniforms);
    LAYOUT_FIELD(DepthOfFieldUniforms, focusDistance);
    LAYOUT_FIELD(DepthOfFieldUniforms, blurScale);
    LAYOUT_FIELD(DepthOfFieldUniforms, largestRadius);
    LAYOUT_FIELD(DepthOfFieldUniforms, sampleDensity);
    LAYOUT_FIELD(DepthOfFieldUniforms, carriesBackground);
    LAYOUT_FIELD(DepthOfFieldUniforms, background);
    LAYOUT_SIZE(MotionUniforms);
    LAYOUT_FIELD(MotionUniforms, viewProjection);
    LAYOUT_FIELD(MotionUniforms, previousViewProjection);
    LAYOUT_FIELD(MotionUniforms, previousModel);
    LAYOUT_FIELD(MotionUniforms, targetSize);
    for (uint i = 0; i < 3; i++) out[n++] = as_type<uint>(steelUnderFilm[i]);
    out[n++] = finishPlain;
    out[n++] = finishCotesDeGeneve;
    out[n++] = finishPerlage;
    out[n++] = finishCircularGraining;
}

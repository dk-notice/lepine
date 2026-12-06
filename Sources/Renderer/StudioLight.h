// The step 7a studio light on a drawn surface, kept as its diffuse and specular parts: shared by
// the plain studio shading (Shaders.metal) and the one with screen-space ambient occlusion
// (AmbientOcclusion.metal), which darkens the two parts differently.
#pragma once
#include <metal_stdlib>
#include "EnvironmentMapping.h"
#include "MeshShading.h"
using namespace metal;

// The studio's light leaving a surface towards the camera.
struct StudioLight {
    float3 diffuse;
    float3 specular;
};

static inline StudioLight studioLight(Fragment in, constant FrameUniforms &frame, constant DrawUniforms &draw,
                                      constant float4 *irradianceTerms, texture2d<float> prefiltered,
                                      texture2d<float> dfgTable) {
    constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    float3 n = normalize(in.normal);
    float3 v = normalize(frame.cameraPosition - in.worldPosition);
    float NoV = max(dot(n, v), 1e-4);

    float roughness = clampedRoughness(filteredRoughness(draw.roughness, n));
    Brushing grooves = brushing(draw.finish, draw.anisotropy, draw.finishCenter, in.objectPosition,
                                in.objectNormal, draw.model, n);
    float3 r = specularDirection(n, v, grooves, roughness);
    float3 f0 = specularColor(draw.baseColor, draw.metallic, draw.reflectance);
    float3 albedo = diffuseColor(draw.baseColor, draw.metallic);

    // Split-sum specular with Filament's energy compensation for light scattered more than once
    // among the microfacets, which keeps rough metals from going dark.
    float2 dfg = dfgTable.sample(table, float2(NoV, roughness)).xy;
    SpecularWeight weight = specularWeight(f0, draw.filmThickness, dfg, NoV);
    float lod = roughness * (frame.prefilteredLevels - 1);
    StudioLight light;
    light.specular = weight.reflected * weight.energyCompensation
        * prefiltered.sample(environment, equirectFromDirection(inStudio(r, frame.environmentTurn)), level(lod)).rgb;
    light.diffuse = albedo * (1 - weight.reflected) * irradiance(inStudio(n, frame.environmentTurn), irradianceTerms);
    return light;
}


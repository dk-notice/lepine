// The step 7a studio light on a drawn surface, kept as its diffuse and specular parts: shared by
// the plain studio shading (Shaders.metal) and the one with screen-space ambient occlusion
// (AmbientOcclusion.metal), which darkens the two parts differently. With cast shadows (step
// 13b-1, CastShadows.h), the shadow lights' share is kept apart as `direct`, already shadowed.
#pragma once
#include <metal_stdlib>
#include "CastShadows.h"
#include "EnvironmentMapping.h"
#include "MeshShading.h"
using namespace metal;

// The studio's light leaving a surface towards the camera.
struct StudioLight {
    float3 diffuse;
    float3 specular;
    // With cast shadows: the shadow lights' diffuse and specular light that reaches the surface,
    // and `diffuse` and `specular` are the rest of the studio's. Without, zero.
    float3 direct;
};

// The shadow lights' inputs, bound only to a pipeline that casts shadows (`ShadowMaps`).
struct ShadowInputs {
    constant ShadowUniforms *uniforms;
    constant float4 *irradianceTerms;  // nine per light, as `irradianceTerms` for the whole studio
    texture2d_array<float> prefiltered; // each light blurred as `prefiltered`, one slice each
    depth2d_array<float> maps;
};

static inline StudioLight studioLight(Fragment in, constant FrameUniforms &frame, constant DrawUniforms &draw,
                                      constant float4 *irradianceTerms, texture2d<float> prefiltered,
                                      texture2d<float> dfgTable, ShadowInputs shadows) {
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
    float2 turn = float2(frame.environmentTurn, frame.lightTurn);
    float2 reflected = equirectFromDirection(inStudio(r, turn));
    float3 facing = inStudio(n, turn);
    StudioLight light;
    light.specular = weight.reflected * weight.energyCompensation
        * prefiltered.sample(environment, reflected, level(lod)).rgb;
    light.diffuse = albedo * (1 - weight.reflected) * irradiance(facing, irradianceTerms);
    light.direct = 0;
    if (castShadows) {
        // Each light's share, taken from the whole and given back as far as its map lets it
        // reach: in the open the sum is the whole studio's light, as without shadows.
        float turn = 2 * M_PI_F * gradientNoise(in.position.xy + 5.588238 * float(shadows.uniforms->seed % 64));
        float3 shareDiffuse = 0, shareSpecular = 0;
        for (uint k = 0; k < SHADOW_LIGHT_COUNT; k++) {
            float3 d = albedo * (1 - weight.reflected) * irradiance(facing, shadows.irradianceTerms + 9 * k);
            float3 s = weight.reflected * weight.energyCompensation
                * shadows.prefiltered.sample(environment, reflected, k, level(lod)).rgb;
            shareDiffuse += d;
            shareSpecular += s;
            float2 lit = lightVisibility(shadows.uniforms->lights[k], *shadows.uniforms, shadows.maps, k,
                                         in.worldPosition, n, r, roughness * roughness, turn);
            // A strength below 1 gives back part of the blocked light: fainter shadows.
            lit = mix(1.0, lit, saturate(shadows.uniforms->strength));
            light.direct += lit.x * d + lit.y * s;
        }
        light.diffuse = max(light.diffuse - shareDiffuse, 0.0);
        light.specular = max(light.specular - shareSpecular, 0.0);
    }
    return light;
}

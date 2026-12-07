// The shadow maps (step 13b-1, CastShadows.h): each shadow light's view of the scene, depth only,
// drawn as one layer of a texture array per light in a single pass (an instance per light).
#include <metal_stdlib>
#include "CastShadows.h"
#include "MeshShading.h"
using namespace metal;

struct ShadowMapVertex {
    float4 position [[position]];
    uint slice [[render_target_array_index]];
};

vertex ShadowMapVertex shadowMapVertex(uint id [[vertex_id]], uint light [[instance_id]],
                                       const device MeshVertex *vertices [[buffer(0)]],
                                       constant ShadowUniforms &shadows [[buffer(1)]],
                                       constant DrawUniforms &draw [[buffer(2)]]) {
    float4 world = draw.model * float4(float3(vertices[id].position), 1);
    float4 m = shadows.lights[light].toMap * world;
    ShadowMapVertex out;
    // Texture coordinates to clip space: v runs down the texture, y up the clip square.
    out.position = float4(m.x * 2 - 1, 1 - m.y * 2, m.z, 1);
    out.slice = light;
    return out;
}

#include "LayoutCheck.h"

kernel void layoutOfShadowMaps(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(ShadowLight);
    LAYOUT_FIELD(ShadowLight, toMap);
    LAYOUT_FIELD(ShadowLight, direction);
    LAYOUT_FIELD(ShadowLight, spread);
    LAYOUT_FIELD(ShadowLight, texelsPerMM);
    LAYOUT_FIELD(ShadowLight, depthPerMM);
    LAYOUT_SIZE(ShadowUniforms);
    LAYOUT_FIELD(ShadowUniforms, lights);
    LAYOUT_FIELD(ShadowUniforms, seed);
    LAYOUT_FIELD(ShadowUniforms, bias);
    LAYOUT_FIELD(ShadowUniforms, strength);
    out[n++] = SHADOW_LIGHT_COUNT;
}

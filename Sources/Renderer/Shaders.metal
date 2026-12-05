// Shaders for drawing meshes. Step 2: one plain material color per mesh, lit by key lights and a
// soft fill; physically based materials replace this in step 7a.
//
// The structs below must match their Swift twins in FrameRenderer.swift field for field (float3
// takes 16 bytes on both sides).
#include <metal_stdlib>
using namespace metal;

struct MeshVertex {
    packed_float3 position;
    packed_float3 normal;
};

struct FrameUniforms {
    float4x4 viewProjection;
    float3 cameraPosition;
    float3 lightDirection;   // towards the light, world space, unit length
};

struct DrawUniforms {
    float4x4 model;          // rotation and translation only, so it also turns normals
    float3 baseColor;        // linear RGB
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

fragment float4 meshFragment(Fragment in [[stage_in]],
                             constant FrameUniforms &frame [[buffer(1)]],
                             constant DrawUniforms &draw [[buffer(2)]]) {
    float3 n = normalize(in.normal);
    float3 v = normalize(frame.cameraPosition - in.worldPosition);
    // Key lights: one on the back's side, and its mirror image on the dial's side (step 4b), so
    // the dial reads white rather than lit only by the fill. A face sees at most one of them.
    float diffuse = 0.0, specular = 0.0;
    for (float3 l : {frame.lightDirection, frame.lightDirection * float3(1, 1, -1)}) {
        // Diffuse plus a tight Blinn-Phong highlight, enough to read the shape.
        float d = max(dot(n, l), 0.0);
        diffuse += d;
        specular += pow(max(dot(n, normalize(l + v)), 0.0), 60.0) * (d > 0 ? 1.0 : 0.0);
    }
    // Fill: brighter from above (+Y) than below, so faces turned away from a key aren't black.
    float fill = 0.25 + 0.15 * n.y;

    float3 color = draw.baseColor * (0.8 * diffuse + fill) + 0.6 * specular;
    return float4(color, 1);
}

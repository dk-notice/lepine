// Ray-traced studio light (step 7b-1): the parts reflect each other and shadow the studio.
//
// Two stages. `gBufferFragment` rasterizes the scene as usual, but writes each pixel's surface
// (position, normal, roughness, colors) instead of its light. `traceStudioLight` then follows
// random paths from those surfaces through the scene with Metal's hardware ray tracing and
// averages them. The light is the studio alone (no lamps placed in code), so:
//
// - Specular: one reflection ray per path, drawn from the surface's GGX lobe. If it leaves the
//   movement, the studio is read as in step 7a (the blurred studio along the mirror direction,
//   which is noise-free); if it hits a part, that part's own reflection is followed one bounce
//   further, and a path still inside the movement after that is taken as dark. So reflections
//   of neighbors appear, and gaps and overhangs go dark.
// - Diffuse (non-metals: the dial, its printing, the rubies), on the visible surface and on a part
//   a reflection hits: the step 7a light, less the studio light a cosine-weighted ray finds
//   blocked. The unblocked part of the estimate is exact, so
//   open faces stay noise-free and only shadowed places need many samples (a control variate).
//
// The split-sum weights (Karis 2013, as Filament uses them) stay as in Shaders.metal; only the
// light they multiply changes. With no part in the way every path gives the 7a result.
#include <metal_stdlib>
#include <metal_raytracing>
#include "EnvironmentMapping.h"
#include "MeshShading.h"
using namespace metal;
using namespace raytracing;

struct GBuffer {
    float4 position [[color(0)]];        // world position; w 1 where a mesh covers the pixel
    float4 normal [[color(1)]];          // world normal; w the finish's groove angle (grooveAngle)
    float4 specular [[color(2)]];        // reflectance at normal incidence (f0); w the anisotropy
    float4 diffuse [[color(3)]];         // diffuse color; w blued steel's film thickness (nm)
    // The rest are for the MetalFX denoiser (step 7b-2); stills write them too, unused.
    float2 motion [[color(4)]];          // pixels from here to where this point was last frame
    float roughness [[color(5)]];        // perceptual roughness, as MetalFX reads it and the tracing too
    float4 specularAlbedo [[color(6)]];  // the split-sum weight the studio's reflection is multiplied by
    // For temporal accumulation: the view depth now, and where this point was last frame.
    float2 depths [[color(7)]];
};

// Where the point was a frame ago, for motion vectors (step 7b-2). Stills pass the current
// frame's matrices as the previous ones, so their motion is zero.
struct MotionUniforms {
    float4x4 viewProjection;          // this frame's, without the camera's jitter
    float4x4 previousViewProjection;  // last frame's, without its jitter
    float4x4 previousModel;           // this mesh's transform last frame
    float2 targetSize;                // pixels
};

struct SurfaceFragment {
    float4 position [[position]];
    float3 worldPosition;
    float3 normal;
    float3 objectPosition;
    float3 objectNormal;
    float4 clip;          // unjittered, this frame
    float4 previousClip;  // unjittered, last frame
};

vertex SurfaceFragment surfaceVertex(uint id [[vertex_id]],
                                     const device MeshVertex *vertices [[buffer(0)]],
                                     constant FrameUniforms &frame [[buffer(1)]],
                                     constant DrawUniforms &draw [[buffer(2)]],
                                     constant MotionUniforms &motion [[buffer(3)]]) {
    MeshVertex v = vertices[id];
    float4 world = draw.model * float4(float3(v.position), 1);
    SurfaceFragment out;
    out.position = frame.viewProjection * world;
    out.worldPosition = world.xyz;
    out.normal = (draw.model * float4(float3(v.normal), 0)).xyz;
    out.objectPosition = float3(v.position);
    out.objectNormal = float3(v.normal);
    out.clip = motion.viewProjection * world;
    out.previousClip = motion.previousViewProjection * (motion.previousModel * float4(float3(v.position), 1));
    return out;
}

static float3x3 frameAround(float3 n) {
    float3 up = abs(n.z) < 0.999 ? float3(0, 0, 1) : float3(1, 0, 0);
    float3 t = normalize(cross(up, n));
    return float3x3(t, cross(n, t), n);
}

// A finish's grooves are a line on the surface, so the G-buffer keeps them as one angle, 0 ... π,
// in `frameAround`'s tangent plane; the tracing turns it back into a direction.
static float grooveAngle(float3 grooves, float3 n) {
    float3x3 f = frameAround(n);
    float angle = atan2(dot(grooves, f[1]), dot(grooves, f[0]));
    return angle < 0 ? angle + M_PI_F : angle;
}

static float3 groovesFromAngle(float angle, float3 n) {
    float3x3 f = frameAround(n);
    return normalize(cos(angle) * f[0] + sin(angle) * f[1]);
}

// Clip space to pixels, (0, 0) at the top left as MetalFX expects.
static float2 pixelFromClip(float4 clip, float2 size) {
    float2 ndc = clip.xy / clip.w;
    return float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5) * size;
}

fragment GBuffer gBufferFragment(SurfaceFragment in [[stage_in]],
                                 constant FrameUniforms &frame [[buffer(1)]],
                                 constant DrawUniforms &draw [[buffer(2)]],
                                 constant MotionUniforms &motion [[buffer(3)]],
                                 texture2d<float> dfgTable [[texture(0)]]) {
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    float3 n = normalize(in.normal);
    float3 f0 = specularColor(draw.baseColor, draw.metallic, draw.reflectance);
    float roughness = clampedRoughness(draw.roughness);
    float NoV = max(dot(n, normalize(frame.cameraPosition - in.worldPosition)), 1e-4);
    float2 dfg = dfgTable.sample(table, float2(NoV, roughness)).xy;
    Brushing grooves = brushing(draw.finish, draw.anisotropy, draw.finishCenter, in.objectPosition,
                                in.objectNormal, draw.model, n);
    GBuffer out;
    out.position = float4(in.worldPosition, 1);
    out.normal = float4(n, grooves.anisotropy > 0 ? grooveAngle(grooves.grooves, n) : 0);
    out.specular = float4(f0, grooves.anisotropy);
    out.diffuse = float4(diffuseColor(draw.baseColor, draw.metallic), draw.filmThickness);
    out.motion = pixelFromClip(in.previousClip, motion.targetSize) - pixelFromClip(in.clip, motion.targetSize);
    out.roughness = draw.roughness;
    SpecularWeight weight = specularWeight(f0, draw.filmThickness, dfg, NoV);
    out.specularAlbedo = float4(weight.reflected * weight.energyCompensation, 1);
    out.depths = float2(in.clip.w, in.previousClip.w);  // clip w is the distance along the view
    return out;
}

// Twins of InstanceData and MeshReference in SceneAccelerationStructures.swift, and of
// TraceUniforms in RayTracedLighting.swift.
struct InstanceData {
    float4x4 model;
    float3 baseColor;
    float metallic;
    float roughness;
    float reflectance;
    uint mesh;
    float anisotropy;
    uint finish;
    float filmThickness;
    float2 finishCenter;
};

struct MeshReference {
    const device MeshVertex *vertices;
    const device uint *indices;
};

struct TraceUniforms {
    float3 cameraPosition;
    float environmentTurn;
    float prefilteredLevels;
    uint firstSample;
    uint sampleCount;
    uint totalSamples;
    uint sequenceOffset;    // added to each path's number: a new set of rays each window frame
    uint forDenoiser;       // nonzero: uncovered pixels get `background` instead of nothing
    uint writesStudioLight; // nonzero: also write the visible surface's studio-only light (texture 7)
    float4 background;      // the light that tone-maps to the background color (for the denoiser)
};

// A surface being lit, in world space.
struct Surface {
    float3 position;
    float3 normal;
    float3 toViewer;
    float3 specular;
    float3 diffuse;
    float roughness;  // perceptual, clamped
    Brushing grooves; // its finish, if any (step 7c-1)
    float filmThickness; // blued steel's oxide, nm (step 7c-2)
};

// Everything the lighting reads besides the surface.
struct Studio {
    texture2d<float> prefiltered;
    texture2d<float> dfgTable;
    constant float4 *irradianceTerms;
    float turn;
    float levels;
};

// Paths stop after this many reflection rays: the first from the visible surface, the second
// from the part it hit.
constant int reflectionRays = 2;
// The blurred studio's level used for the light a diffuse ray finds blocked: roughness 0.6,
// broad enough to keep the lamps from speckling the shadows, narrow enough to keep their
// direction.
constant float blockedLightLevel = 3;

// Rays start this far off the surface (millimeters) so they don't hit the face they leave:
// many times a float's step at the movement's size (about 2e-6 at 20 mm), far below its
// smallest gap.
constant float rayOffset = 5e-4;

// --- Sampling ---------------------------------------------------------------------------------

// A pixel's own random offset for each dimension (PCG hash, Jarzynski and Olano, JCGT 2020).
static uint pcg(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

// A point on the unit square for path `i`'s use number `dimension`. The first two dimensions
// (the visible surface's diffuse and reflection rays, most of the image) take the i-th point of
// the R2 sequence (Roberts, 2018), evenly spread for every count, shifted by the pixel's own
// offset for that dimension (Cranley-Patterson rotation) so neighboring pixels don't repeat each
// other's pattern. Later dimensions take independent random points: the same sequence again
// would tie the second reflection's direction to the first's, and a path multiplies the two.
static float2 samplePoint(uint i, uint2 pixel, uint dimension) {
    uint h = pcg(pixel.x + pcg(pixel.y + pcg(dimension)));
    if (dimension >= 2) {
        uint a = pcg(h ^ i), b = pcg(a);
        return float2(a >> 8, b >> 8) / 16777216.0;
    }
    float2 shift = float2(h & 0xffffu, h >> 16) / 65536.0;
    return fract(float2(0.5) + float(i) * float2(0.7548776662466927, 0.5698402909980532) + shift);
}

// A direction above the surface, more often near its normal (density cos θ / π).
static float3 cosineDirection(float2 u, float3 n) {
    float r = sqrt(u.x), phi = 2 * M_PI_F * u.y;
    return frameAround(n) * float3(r * cos(phi), r * sin(phi), sqrt(max(0.0, 1 - u.x)));
}

// A half-vector from the GGX distribution of roughness a (= perceptual²), around n.
static float3 ggxHalfVector(float2 u, float a, float3 n) {
    float phi = 2 * M_PI_F * u.x;
    float cosTheta = sqrt((1 - u.y) / (1 + (a * a - 1) * u.y));
    float sinTheta = sqrt(1 - cosTheta * cosTheta);
    return frameAround(n) * float3(sinTheta * cos(phi), sinTheta * sin(phi), cosTheta);
}

// The same for a grooved surface: anisotropic GGX, rougher across the grooves than along them,
// a · (1 ± anisotropy) as in Filament. Drawn by stretching the slopes of GGX of roughness 1,
// which is exact for GGX (Heitz, "Understanding the masking-shadowing function", JCGT 2014).
// At u.y the same tan θ as `ggxHalfVector`, so with no anisotropy the two agree.
static float3 anisotropicHalfVector(float2 u, float a, Brushing b, float3 n) {
    float across = max(a * (1 + b.anisotropy), 1e-4), along = max(a * (1 - b.anisotropy), 1e-4);
    float phi = 2 * M_PI_F * u.x;
    float tanTheta = sqrt(u.y / max(1 - u.y, 1e-7));
    float3 t = cross(b.grooves, n);
    return normalize(t * (tanTheta * cos(phi) * across) + b.grooves * (tanTheta * sin(phi) * along) + n);
}

// --- Shading --------------------------------------------------------------------------------

static float3 blurredStudio(Studio studio, float3 direction, float lod) {
    constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    return studio.prefiltered.sample(environment, equirectFromDirection(inStudio(direction, studio.turn)),
                                     level(lod)).rgb;
}

// The visible part a ray hits, lit later as any surface.
static Surface surfaceAt(intersection_result<triangle_data, instancing> hit, ray r,
                         const device InstanceData *instances, const device MeshReference *meshes) {
    InstanceData instance = instances[hit.instance_id];
    MeshReference mesh = meshes[instance.mesh];
    uint first = hit.primitive_id * 3;
    float2 b = hit.triangle_barycentric_coord;
    float3 n0 = float3(mesh.vertices[mesh.indices[first]].normal);
    float3 n1 = float3(mesh.vertices[mesh.indices[first + 1]].normal);
    float3 n2 = float3(mesh.vertices[mesh.indices[first + 2]].normal);
    float3 objectNormal = n0 * (1 - b.x - b.y) + n1 * b.x + n2 * b.y;
    Surface s;
    s.position = r.origin + r.direction * hit.distance;
    s.normal = normalize((instance.model * float4(objectNormal, 0)).xyz);
    s.toViewer = -r.direction;
    // Near a curved part's outline the smoothed normal can face away from the ray that hit it;
    // a reflection from it would start inside the part and leak out through its culled faces.
    if (dot(s.normal, s.toViewer) < 0) s.normal = -s.normal;
    s.specular = specularColor(instance.baseColor, instance.metallic, instance.reflectance);
    s.diffuse = diffuseColor(instance.baseColor, instance.metallic);
    s.roughness = clampedRoughness(instance.roughness);
    s.filmThickness = instance.filmThickness;
    // The finish is laid out in the part's own frame: the hit point taken back into it (the
    // transform is a rotation and a translation, so its inverse is the transposed rotation).
    float3x3 rotation = float3x3(instance.model[0].xyz, instance.model[1].xyz, instance.model[2].xyz);
    float3 objectPosition = transpose(rotation) * (s.position - instance.model[3].xyz);
    s.grooves = brushing(instance.finish, instance.anisotropy, instance.finishCenter, objectPosition,
                         objectNormal, instance.model, s.normal);
    return s;
}

// The step 7a light leaving `s` towards the viewer: what every path gives when no ray finds a
// part, so the paths differ from it only where something is in the way. Temporal accumulation
// averages that difference over frames and adds it back to this exact, noise-free light.
static float3 studioOnlyLight(Surface s, Studio studio) {
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    float NoV = max(dot(s.normal, s.toViewer), 1e-4);
    float2 dfg = studio.dfgTable.sample(table, float2(NoV, s.roughness)).xy;
    SpecularWeight weight = specularWeight(s.specular, s.filmThickness, dfg, NoV);
    float lod = s.roughness * (studio.levels - 1);
    float3 diffuse = s.diffuse * (1 - weight.reflected) * irradiance(inStudio(s.normal, studio.turn), studio.irradianceTerms);
    float3 r = specularDirection(s.normal, s.toViewer, s.grooves, s.roughness);
    return diffuse + weight.reflected * weight.energyCompensation * blurredStudio(studio, r, lod);
}

// One random path's light leaving the visible surface `first` towards the camera.
static float3 tracePath(Surface first, uint sampleIndex, uint2 pixel, Studio studio,
                        instance_acceleration_structure scene,
                        const device InstanceData *instances, const device MeshReference *meshes) {
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    intersector<triangle_data, instancing> closest;
    closest.assume_geometry_type(geometry_type::triangle);
    closest.force_opacity(forced_opacity::opaque);
    // Meshes are closed, so culling back faces keeps a ray from stopping at a part's inside.
    // The rasterizer calls their front faces counterclockwise (seen on screen, y up); Metal's
    // intersector names the same faces clockwise, its default. Found in step 7b-1: set to
    // counterclockwise, rays hit the inside of each part's far face, which shadows still
    // survive but reflections don't (`aPolishedFloorReflectsAPartBesideIt` fails).
    closest.set_triangle_front_facing_winding(winding::clockwise);
    closest.set_triangle_cull_mode(triangle_cull_mode::back);
    intersector<triangle_data, instancing> blocked = closest;
    blocked.accept_any_intersection(true);

    float3 light = 0;
    float3 throughput = 1;
    Surface s = first;
    for (int bounce = 0; bounce < reflectionRays; bounce++) {
        float3 n = s.normal, v = s.toViewer;
        float NoV = max(dot(n, v), 1e-4);
        // Where the studio is read when the reflection leaves the movement: the mirror
        // direction, bent across a finish's grooves exactly as the studio-only light reads it.
        float3 mirror = specularDirection(n, v, s.grooves, s.roughness);
        float2 dfg = studio.dfgTable.sample(table, float2(NoV, s.roughness)).xy;
        SpecularWeight specular = specularWeight(s.specular, s.filmThickness, dfg, NoV);
        float3 reflected = specular.reflected;
        float lod = s.roughness * (studio.levels - 1);
        float3 origin = s.position + n * rayOffset;

        if (any(s.diffuse > 0)) {
            float3 diffuseLight = irradiance(inStudio(n, studio.turn), studio.irradianceTerms);
            float3 l = cosineDirection(samplePoint(sampleIndex, pixel, 2 * bounce), n);
            ray r(origin, l, 0, INFINITY);
            if (blocked.intersect(r, scene).type != intersection_type::none) {
                diffuseLight -= blurredStudio(studio, l, blockedLightLevel);
            }
            light += throughput * s.diffuse * (1 - reflected) * diffuseLight;
        }

        float3 weight = reflected * specular.energyCompensation;
        float2 u = samplePoint(sampleIndex, pixel, 2 * bounce + 1);
        float a = s.roughness * s.roughness;
        float3 h = s.grooves.anisotropy > 0 ? anisotropicHalfVector(u, a, s.grooves, n) : ggxHalfVector(u, a, n);
        float3 l = reflect(-v, h);
        if (dot(l, n) <= 0) {
            // Drawn below the surface: no ray, the studio as in step 7a.
            light += throughput * weight * blurredStudio(studio, mirror, lod);
            break;
        }
        ray r(origin, l, 0, INFINITY);
        intersection_result<triangle_data, instancing> hit = closest.intersect(r, scene);
        if (hit.type == intersection_type::none) {
            light += throughput * weight * blurredStudio(studio, mirror, lod);
            break;
        }
        // Still inside the movement after the last ray: taken as dark.
        throughput *= weight;
        float roughness = s.roughness;
        s = surfaceAt(hit, r, instances, meshes);
        // A part seen in a rough reflection is taken as at least as rough as the surface showing
        // it ("path regularization", as in Kaplanyan and Dachsbacher, 2013): a polished neighbor
        // mirroring a lamp otherwise speckles a rough plate with single bright pixels.
        s.roughness = max(s.roughness, roughness);
    }
    return light;
}

// Adds `sampleCount` paths per pixel to `light`, as their share of `totalSamples`; the first
// batch overwrites it. Alpha 1 marks covered pixels, as the 7a pass does.
kernel void traceStudioLight(texture2d<float, access::read> gPosition [[texture(0)]],
                             texture2d<float, access::read> gNormal [[texture(1)]],
                             texture2d<float, access::read> gSpecular [[texture(2)]],
                             texture2d<float, access::read> gDiffuse [[texture(3)]],
                             texture2d<float, access::read_write> light [[texture(4)]],
                             texture2d<float> prefiltered [[texture(5)]],
                             texture2d<float> dfgTable [[texture(6)]],
                             texture2d<float, access::write> studioLight [[texture(7)]],
                             texture2d<float, access::read> gRoughness [[texture(8)]],
                             constant TraceUniforms &trace [[buffer(0)]],
                             constant float4 *irradianceTerms [[buffer(1)]],
                             instance_acceleration_structure scene [[buffer(2)]],
                             const device InstanceData *instances [[buffer(3)]],
                             const device MeshReference *meshes [[buffer(4)]],
                             uint2 pixel [[thread_position_in_grid]]) {
    if (pixel.x >= light.get_width() || pixel.y >= light.get_height()) return;
    float4 position = gPosition.read(pixel);
    if (position.w == 0) {
        light.write(trace.forDenoiser ? float4(trace.background.rgb, 1) : float4(0), pixel);
        return;
    }
    float4 normal = gNormal.read(pixel);
    Surface s;
    s.position = position.xyz;
    s.normal = normalize(normal.xyz);
    s.toViewer = normalize(trace.cameraPosition - position.xyz);
    float4 specular = gSpecular.read(pixel);
    s.specular = specular.rgb;
    float4 diffuse = gDiffuse.read(pixel);
    s.diffuse = diffuse.rgb;
    s.filmThickness = diffuse.w;
    s.roughness = clampedRoughness(gRoughness.read(pixel).r);
    s.grooves.anisotropy = specular.w;
    s.grooves.grooves = specular.w > 0 ? groovesFromAngle(normal.w, s.normal) : float3(0);
    Studio studio = { prefiltered, dfgTable, irradianceTerms, trace.environmentTurn, trace.prefilteredLevels };
    if (trace.writesStudioLight) studioLight.write(float4(studioOnlyLight(s, studio), 1), pixel);

    float3 sum = 0;
    for (uint i = trace.firstSample; i < trace.firstSample + trace.sampleCount; i++) {
        sum += tracePath(s, i + trace.sequenceOffset, pixel, studio, scene, instances, meshes);
    }
    float3 before = trace.firstSample == 0 ? float3(0) : light.read(pixel).rgb;
    light.write(float4(before + sum / float(trace.totalSamples), 1), pixel);
}

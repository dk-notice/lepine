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
// - Diffuse (non-metals: the dial and its printing; clear rubies get none), on the visible surface and on a part
//   a reflection hits: the step 7a light, less the studio light a cosine-weighted ray finds
//   blocked. The unblocked part of the estimate is exact, so
//   open faces stay noise-free and only shadowed places need many samples (a control variate).
//
// - Clear parts (ruby, step 7c-3): a path either reflects as above or enters the part, bent by
//   Snell's law, loses light by Beer–Lambert absorption on its way through, and leaves where
//   Fresnel's law lets it (or reflects inside), then goes on to whatever it meets beyond.
//
// The split-sum weights (Karis 2013, as Filament uses them) stay as in Shaders.metal; only the
// light they multiply changes. With no part in the way every path gives the 7a result, except on
// clear parts, which the studio-lit picture draws opaque.
#include <metal_stdlib>
#include <metal_raytracing>
#include "EnvironmentMapping.h"
#include "Finite.h"
#include "MeshShading.h"
#include "Motion.h"
using namespace metal;
using namespace raytracing;

struct GBuffer {
    float4 position [[color(0)]];        // world position; w 1 where a mesh covers the pixel
    float4 normal [[color(1)]];          // world normal; w the finish's groove angle (grooveAngle)
    float4 specular [[color(2)]];        // reflectance at normal incidence (f0); w the anisotropy
    float4 diffuse [[color(3)]];         // diffuse color; w blued steel's film thickness (nm);
                                         // on a clear part, its absorption with w −1 − fluorescence
    // The rest are for the MetalFX denoiser (step 7b-2); stills write them too, unused.
    float2 motion [[color(4)]];          // pixels from here to where this point was last frame
    float roughness [[color(5)]];        // perceptual roughness, as MetalFX reads it and the tracing too
    float4 specularAlbedo [[color(6)]];  // the split-sum weight the studio's reflection is multiplied by
    // For temporal accumulation: the view depth now, and where this point was last frame.
    float2 depths [[color(7)]];
};

// The vertex stage of every pass that writes motion vectors (Motion.h): this one, and the
// studio-lit passes with temporal antialiasing (step 7d-1).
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

fragment GBuffer gBufferFragment(SurfaceFragment in [[stage_in]],
                                 constant FrameUniforms &frame [[buffer(1)]],
                                 constant DrawUniforms &draw [[buffer(2)]],
                                 constant MotionUniforms &motion [[buffer(3)]],
                                 texture2d<float> dfgTable [[texture(0)]]) {
    constexpr sampler table(filter::linear, address::clamp_to_edge);
    float3 n = normalize(in.normal);
    float3 f0 = specularColor(draw.baseColor, draw.metallic, draw.reflectance);
    // The tracing reads the roughness back from here, so both lightings widen highlights alike.
    float perceptualRoughness = filteredRoughness(draw.roughness, n);
    float roughness = clampedRoughness(perceptualRoughness);
    float NoV = max(dot(n, normalize(frame.cameraPosition - in.worldPosition)), 1e-4);
    float2 dfg = dfgTable.sample(table, float2(NoV, roughness)).xy;
    Brushing grooves = brushing(draw.finish, draw.anisotropy, draw.finishCenter, in.objectPosition,
                                in.objectNormal, draw.model, n);
    GBuffer out;
    out.position = float4(in.worldPosition, 1);
    out.normal = float4(n, grooves.anisotropy > 0 ? grooveAngle(grooves.grooves, n) : 0);
    out.specular = float4(f0, grooves.anisotropy);
    // A clear part has no diffuse color, so the slot carries its absorption, and w its
    // fluorescence as −1 − fluorescence: negative marks a clear part (a film never is). The
    // G-buffer has no free target left (Metal allows eight).
    out.diffuse = isClear(draw.absorption) ? float4(draw.absorption, -1 - draw.fluorescence)
                                           : float4(diffuseColor(draw.baseColor, draw.metallic), draw.filmThickness);
    out.motion = motionVector(in, motion.targetSize);
    out.roughness = perceptualRoughness;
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
    float3 absorption;
    float fluorescence;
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
    uint fillsBackground;   // nonzero: uncovered pixels get `background` instead of nothing (for
                            // MetalFX, and for a supersampled still, whose batches cover a pixel
                            // differently at its edges)
    uint writesStudioLight; // nonzero: also write the visible surface's studio-only light (texture 7)
    float4 background;      // the light that tone-maps to the background color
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
    float3 absorption;   // per mm; nonzero: a clear part, light passes into it (step 7c-3)
    float fluorescence;  // a clear part's share of absorbed green and blue given back as red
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

// A path entering a clear part reflects off its faces inside at most this many times before it
// is taken as dark; a ray meeting a face beyond the critical angle reflects in full, and a jewel
// ring can hold one for several reflections.
constant int insideReflections = 6;
// A path that passes through clear parts may take this many reflection rays beyond
// `reflectionRays`, so a pivot seen through a cap jewel still reflects the studio.
constant int extraRaysThroughClearParts = 1;
// Sample dimensions for clear parts' choices start here, past those `tracePath` uses for its
// diffuse and reflection rays.
constant uint clearPartDimensions = 16;
// Instance masks (SceneAccelerationStructures.swift): shadow rays look for opaque parts only, so
// clear parts cast no shadow (light through them is neither bent nor absorbed on its way to what
// lies beneath; it is on its way out to the viewer).
constant uint opaqueParts = 1;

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
    // In 32-bit fixed point (the two constants are R2's 0.75487766 and 0.56984029 times 2^32,
    // 2^31 its 0.5): a window's path numbers keep growing, and in floats the points fell onto a
    // grid past 2^20 and stood still past 2^24 (`SampleSequenceTests`).
    uint2 r = 0x80000000u + i * uint2(3242174889u, 2447445414u);
    return fract(float2(r >> 8) / 16777216.0 + shift);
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
    // cos θ can round to just over 1, and the root of a negative number is not-a-number: the one
    // cause of the dropped paths found on the whole movement (step 12-3, `BadPathTests`).
    float sinTheta = sqrt(max(0.0, 1 - cosTheta * cosTheta));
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

// Whether a ray can be traced: a finite origin and a finite direction of some length (step 12-3).
// What Metal's intersector does with any other is undefined; a path that would trace one is
// dropped instead (`traceStudioLight`), the first guess at the GPU hangs (`docs/bugs.md`).
static bool isTraceable(float3 origin, float3 direction) {
    return isFinite(origin) && isFinite(direction) && dot(direction, direction) > 1e-12;
}

// --- Shading --------------------------------------------------------------------------------

static float3 blurredStudio(Studio studio, float3 direction, float lod) {
    constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    return studio.prefiltered.sample(environment, equirectFromDirection(inStudio(direction, studio.turn)),
                                     level(lod)).rgb;
}

// The smoothed normal at a hit, in the part's own frame, pointing out of the part.
static float3 objectNormalAt(intersection_result<triangle_data, instancing> hit,
                             const device InstanceData *instances, const device MeshReference *meshes) {
    MeshReference mesh = meshes[instances[hit.instance_id].mesh];
    uint first = hit.primitive_id * 3;
    float2 b = hit.triangle_barycentric_coord;
    float3 n0 = float3(mesh.vertices[mesh.indices[first]].normal);
    float3 n1 = float3(mesh.vertices[mesh.indices[first + 1]].normal);
    float3 n2 = float3(mesh.vertices[mesh.indices[first + 2]].normal);
    return n0 * (1 - b.x - b.y) + n1 * b.x + n2 * b.y;
}

// The visible part a ray hits, lit later as any surface.
static Surface surfaceAt(intersection_result<triangle_data, instancing> hit, ray r,
                         const device InstanceData *instances, const device MeshReference *meshes) {
    InstanceData instance = instances[hit.instance_id];
    float3 objectNormal = objectNormalAt(hit, instances, meshes);
    Surface s;
    s.position = r.origin + r.direction * hit.distance;
    s.normal = normalize((instance.model * float4(objectNormal, 0)).xyz);
    s.toViewer = -r.direction;
    // Near a curved part's outline the smoothed normal can face away from the ray that hit it;
    // a reflection from it would start inside the part and leak out through its culled faces.
    if (dot(s.normal, s.toViewer) < 0) s.normal = -s.normal;
    s.specular = specularColor(instance.baseColor, instance.metallic, instance.reflectance);
    s.absorption = instance.absorption;
    s.fluorescence = instance.fluorescence;
    s.diffuse = isClear(s.absorption) ? float3(0) : diffuseColor(instance.baseColor, instance.metallic);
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

// --- Clear parts (step 7c-3) -----------------------------------------------------------------

// The share of light a smooth face between two clear media reflects (Fresnel's equations,
// unpolarized light): `cosine` of the angle of incidence, `eta` the far side's refractive index
// over the near side's. 1 beyond the critical angle (total internal reflection).
static float fresnelDielectric(float cosine, float eta) {
    float sinT2 = (1 - cosine * cosine) / (eta * eta);
    if (sinT2 >= 1) return 1;
    float cosT = sqrt(1 - sinT2);
    float rs = (cosine - eta * cosT) / (cosine + eta * cosT);
    float rp = (eta * cosine - cosT) / (eta * cosine + cosT);
    return 0.5 * (rs * rs + rp * rp);
}

// A clear material's refractive index from its reflectance at normal incidence, f0 =
// ((n − 1) / (n + 1))², so the one number `Material.reflectance` gives both.
static float refractiveIndex(float3 f0) {
    float r = sqrt(clamp(f0.g, 0.0, 0.9));
    return (1 + r) / (1 - r);
}

// Ruby glows red: its chromium absorbs green and blue (bands at 410 and 550 nm) and gives much
// of it back at 694 nm, which is why rubies look redder than their absorption alone makes them.
// Traced from the eye we can't follow the light that gets absorbed, so the glow is estimated:
// the studio's light falling on the face the path entered by (unshadowed), the share of its
// green and blue that a passage as long as this path's would absorb, times the part's
// fluorescence, given back as pure red, spread evenly like diffuse light.
static float3 fluorescentGlow(Surface s, float3 transmittance, Studio studio) {
    float3 falling = irradiance(inStudio(s.normal, studio.turn), studio.irradianceTerms);
    float3 absorbed = falling * (1 - transmittance);
    return float3(s.fluorescence * (absorbed.g + absorbed.b), 0, 0);
}

// Where a path inside a clear part comes out: the ray leaving it and how much light got through.
struct Passage {
    bool leaves;         // false: lost inside, taken as dark
    bool untraceable;    // a ray it would have traced isn't (`isTraceable`): the path is dropped
    float3 origin;
    float3 direction;
    float3 transmittance;
};

// Follows a ray that has just entered a clear part of index `eta` from its face to where it
// leaves. At each face it meets, Fresnel's share decides at random whether it reflects back in
// or passes out (so no weight is needed); on the way, e^(−absorption · distance) of it survives.
// Faces are not culled, since inside a part the faces ahead are its back faces. A face of another
// part met first (a jewel set flush in a plate shares its wall) ends the passage there: the path
// goes on from just short of it, unbent, and meets that part next.
static Passage throughClearPart(float3 origin, float3 direction, float3 absorption, float eta,
                                uint sampleIndex, uint2 pixel, uint dimension,
                                instance_acceleration_structure scene,
                                const device InstanceData *instances, const device MeshReference *meshes) {
    intersector<triangle_data, instancing> inside;
    inside.assume_geometry_type(geometry_type::triangle);
    inside.force_opacity(forced_opacity::opaque);
    inside.set_triangle_cull_mode(triangle_cull_mode::none);
    Passage p = { false, false, origin, direction, float3(1) };
    for (int i = 0; i < insideReflections; i++) {
        if (!isTraceable(p.origin, p.direction)) {
            p.untraceable = true;
            return p;
        }
        ray r(p.origin, p.direction, 0, INFINITY);
        intersection_result<triangle_data, instancing> hit = inside.intersect(r, scene);
        if (hit.type == intersection_type::none) {
            // An open mesh; meshes are closed, so this should not happen. Let it out as it is.
            p.leaves = true;
            return p;
        }
        p.transmittance *= exp(-absorption * hit.distance);
        float3 at = p.origin + p.direction * hit.distance;
        InstanceData instance = instances[hit.instance_id];
        float3 outward = normalize((instance.model * float4(objectNormalAt(hit, instances, meshes), 0)).xyz);
        float cosine = dot(outward, p.direction);
        // Not clear: `!isClear(instance.absorption)`, written out because the helper here makes the
        // compiler build slightly different floating-point code, which the ruby's paths magnify
        // into changed pixels (up to 94 levels in 150 pixels of a 640 × 400 still, step 12-1).
        if (all(instance.absorption == 0) || cosine <= 0) {
            p.leaves = true;
            p.origin = at - p.direction * rayOffset;
            return p;
        }
        float reflectance = fresnelDielectric(cosine, 1 / eta);
        if (samplePoint(sampleIndex, pixel, dimension + uint(i)).x < reflectance) {
            p.direction = reflect(p.direction, -outward);
            p.origin = at - outward * rayOffset;
            continue;
        }
        p.leaves = true;
        p.direction = refract(p.direction, -outward, eta);
        p.origin = at + outward * rayOffset;
        return p;
    }
    return p;
}

// One random path's light leaving the visible surface `first` towards the camera. Sets
// `untraceable` and stops if a ray it would trace isn't traceable (`isTraceable`).
static float3 tracePath(Surface first, uint sampleIndex, uint2 pixel, Studio studio,
                        instance_acceleration_structure scene,
                        const device InstanceData *instances, const device MeshReference *meshes,
                        thread bool &untraceable) {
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
    int rays = reflectionRays;
    for (int bounce = 0; bounce < rays; bounce++) {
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
            if (!isTraceable(origin, l)) {
                untraceable = true;
                break;
            }
            ray r(origin, l, 0, INFINITY);
            if (blocked.intersect(r, scene, opaqueParts).type != intersection_type::none) {
                diffuseLight -= blurredStudio(studio, l, blockedLightLevel);
            }
            light += throughput * s.diffuse * (1 - reflected) * diffuseLight;
        }

        float3 weight = reflected * specular.energyCompensation;
        float2 u = samplePoint(sampleIndex, pixel, 2 * bounce + 1);
        float a = s.roughness * s.roughness;
        float3 h = s.grooves.anisotropy > 0 ? anisotropicHalfVector(u, a, s.grooves, n) : ggxHalfVector(u, a, n);

        float3 l = reflect(-v, h);
        if (!isTraceable(origin, l)) {
            untraceable = true;
            break;
        }
        ray r(origin, l, 0, INFINITY);
        // Drawn below the surface: no ray, the studio as in step 7a.
        bool below = dot(l, n) <= 0;
        intersection_result<triangle_data, instancing> hit;
        if (!below) hit = closest.intersect(r, scene);
        bool leaves = below || hit.type == intersection_type::none;
        bool clear = isClear(s.absorption);
        if (leaves) light += throughput * weight * blurredStudio(studio, mirror, lod);

        // A clear part: what isn't reflected goes in, bent about the same microfacet normal the
        // reflection uses. A reflection of the open studio is counted whole above, noise-free as
        // on any part, and the path goes in; a reflection that meets a part competes with going
        // in, half the paths each, counted twice.
        bool goesIn = clear && leaves;
        float3 inWeight = 1 - reflected;
        uint dimension = clearPartDimensions + uint(bounce) * (insideReflections + 1);
        if (clear && !leaves) {
            if (samplePoint(sampleIndex, pixel, dimension).x < 0.5) {
                weight *= 2;
            } else {
                goesIn = true;
                inWeight *= 2;
            }
        }
        if (goesIn) {
            float eta = refractiveIndex(s.specular);
            float3 m = dot(h, v) > 0 ? h : n;
            float3 t = refract(-v, m, 1 / eta);
            Passage p = throughClearPart(s.position - n * rayOffset, t, s.absorption, eta, sampleIndex,
                                         pixel, dimension + 1, scene, instances, meshes);
            if (p.untraceable || (p.leaves && !isTraceable(p.origin, p.direction))) {
                untraceable = true;
                break;
            }
            light += throughput * inWeight * fluorescentGlow(s, p.transmittance, studio);
            if (!p.leaves) break;
            throughput *= inWeight * p.transmittance;
            rays = min(rays + 1, reflectionRays + extraRaysThroughClearParts);
            ray out(p.origin, p.direction, 0, INFINITY);
            intersection_result<triangle_data, instancing> beyond = closest.intersect(out, scene);
            if (beyond.type == intersection_type::none) {
                light += throughput * blurredStudio(studio, p.direction, lod);
                break;
            }
            float roughness = s.roughness;
            s = surfaceAt(beyond, out, instances, meshes);
            s.roughness = max(s.roughness, roughness);
            continue;
        }
        if (leaves) break;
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
// batch overwrites it. Alpha 1 marks covered pixels, as the 7a pass does; with
// `fillsBackground`, every pixel, an uncovered one adding the background's light as its samples.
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
                             device atomic_uint *badPaths [[buffer(5)]],
                             uint2 pixel [[thread_position_in_grid]]) {
    if (pixel.x >= light.get_width() || pixel.y >= light.get_height()) return;
    float4 position = gPosition.read(pixel);
    float3 before = trace.firstSample == 0 ? float3(0) : light.read(pixel).rgb;
    if (position.w == 0) {
        light.write(trace.fillsBackground
                    ? float4(before + trace.background.rgb * float(trace.sampleCount) / float(trace.totalSamples), 1)
                    : float4(0), pixel);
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
    // w −1 − fluorescence marks a clear part (`isClear`, recorded by `gBufferFragment`), its
    // absorption in place of the diffuse color.
    bool clear = diffuse.w < 0;
    s.diffuse = clear ? float3(0) : diffuse.rgb;
    s.absorption = clear ? diffuse.rgb : float3(0);
    s.fluorescence = clear ? -1 - diffuse.w : 0;
    s.filmThickness = max(diffuse.w, 0.0);
    s.roughness = clampedRoughness(gRoughness.read(pixel).r);
    s.grooves.anisotropy = specular.w;
    s.grooves.grooves = specular.w > 0 ? groovesFromAngle(normal.w, s.normal) : float3(0);
    Studio studio = { prefiltered, dfgTable, irradianceTerms, trace.environmentTurn, trace.prefilteredLevels };
    float3 exact = studioOnlyLight(s, studio);
    if (trace.writesStudioLight) studioLight.write(float4(exact, 1), pixel);

    // A path that comes out infinite or not-a-number, or would have traced a ray that isn't
    // traceable, is dropped and counted in `badPaths` (step 12-3): its place is taken by the
    // noise-free studio light, which a path with nothing in its way gives anyway (dark if that
    // isn't finite either). One such path once spread as green patches through the accumulation.
    float3 replacement = isFinite(exact) ? exact : float3(0);
    float3 sum = 0;
    for (uint i = trace.firstSample; i < trace.firstSample + trace.sampleCount; i++) {
        bool untraceable = false;
        float3 path = tracePath(s, i + trace.sequenceOffset, pixel, studio, scene, instances, meshes, untraceable);
        if (untraceable || !isFinite(path)) {
            atomic_fetch_add_explicit(badPaths, 1, memory_order_relaxed);
            path = replacement;
        }
        sum += path;
    }
    light.write(float4(before + sum / float(trace.totalSamples), 1), pixel);
}

#include "LayoutCheck.h"

// Also `opaqueParts`, the instance mask Swift calls `opaqueMask`.
kernel void layoutOfRayTracing(device uint *out [[buffer(0)]]) {
    uint n = 0;
    LAYOUT_SIZE(InstanceData);
    LAYOUT_FIELD(InstanceData, model);
    LAYOUT_FIELD(InstanceData, baseColor);
    LAYOUT_FIELD(InstanceData, metallic);
    LAYOUT_FIELD(InstanceData, roughness);
    LAYOUT_FIELD(InstanceData, reflectance);
    LAYOUT_FIELD(InstanceData, mesh);
    LAYOUT_FIELD(InstanceData, anisotropy);
    LAYOUT_FIELD(InstanceData, finish);
    LAYOUT_FIELD(InstanceData, filmThickness);
    LAYOUT_FIELD(InstanceData, finishCenter);
    LAYOUT_FIELD(InstanceData, absorption);
    LAYOUT_FIELD(InstanceData, fluorescence);
    LAYOUT_SIZE(MeshReference);
    LAYOUT_FIELD(MeshReference, vertices);
    LAYOUT_FIELD(MeshReference, indices);
    LAYOUT_SIZE(TraceUniforms);
    LAYOUT_FIELD(TraceUniforms, cameraPosition);
    LAYOUT_FIELD(TraceUniforms, environmentTurn);
    LAYOUT_FIELD(TraceUniforms, prefilteredLevels);
    LAYOUT_FIELD(TraceUniforms, firstSample);
    LAYOUT_FIELD(TraceUniforms, sampleCount);
    LAYOUT_FIELD(TraceUniforms, totalSamples);
    LAYOUT_FIELD(TraceUniforms, sequenceOffset);
    LAYOUT_FIELD(TraceUniforms, fillsBackground);
    LAYOUT_FIELD(TraceUniforms, writesStudioLight);
    LAYOUT_FIELD(TraceUniforms, background);
    out[n++] = opaqueParts;
}

// For `SampleSequenceTests`: path `first + n`'s first-dimension point for one pixel, so a test
// can check the sequence still spreads its points this far into a window's run.
kernel void samplePointsForTest(device float2 *out [[buffer(0)]], constant uint &first [[buffer(1)]],
                                uint n [[thread_position_in_grid]]) {
    out[n] = samplePoint(first + n, uint2(0), 0);
}

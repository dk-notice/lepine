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
// On the visible surface the studio is split into its two bright lamps and the rest (step 13a,
// "The lamps' shadows" below): a blocked reflection or diffuse ray takes away only the rest,
// and rays aimed at the lamps take away theirs, so the lamps' shadows fall away from them.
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
    float lightTurn;
    float prefilteredLevels;
    uint firstSample;
    uint sampleCount;
    uint totalSamples;
    uint sequenceOffset;    // added to each path's number: a new set of rays each window frame
    uint fillsBackground;   // nonzero: uncovered pixels get `background` instead of nothing (for
                            // MetalFX, and for a supersampled still, whose batches cover a pixel
                            // differently at its edges)
    uint writesStudioLight; // nonzero: also write the visible surface's studio-only light (texture 7)
    uint tracesReflections; // zero: a reflection ray that meets a part only darkens (Lighting → Ray
                            // Tracing → Shadows, step 13a); the part met isn't lit
    uint lampCount;         // the studio's lamp pixels (`StudioLamps`); 0: no lamp shadow rays
    float lampPower;        // their luminance times solid angle, summed
    uint movingCount;       // the moving parts' cylinders in buffer 8 (step 14b-2); 0 for a still
    float4 background;      // the light that tone-maps to the background color
};

// Twin of `SweptCylinder` in Swift: the space a turning part can be in, round its axis.
struct SweptCylinder {
    float3 base;
    float radius;
    float3 axis;
    float start;  // along `axis` from `base`
    float end;
};

// The window frame's moving parts, for marking the pixels whose paths may see them move: a
// path whose rays cross a moving part's cylinder sets `touches`, and the accumulation then keeps
// the pixel's history short (Accumulation.metal). Shadow rays are tested to infinity (a part may
// move into their way), a ray that hits something up to the hit.
struct MovingParts {
    const device SweptCylinder *cylinders;
    uint count;
    bool touches;

    // Whether the ray from `origin` along `direction` (unit) meets a cylinder within `far`.
    // Once one ray has, the rest needn't be tested.
    void test(float3 origin, float3 direction, float far) {
        for (uint i = 0; i < count && !touches; i++) {
            SweptCylinder c = cylinders[i];
            float3 o = origin - c.base;
            float oa = dot(o, c.axis), da = dot(direction, c.axis);
            float near = 0, last = far;
            // Between the end faces.
            if (abs(da) < 1e-8) {
                if (oa < c.start || oa > c.end) continue;
            } else {
                float t0 = (c.start - oa) / da, t1 = (c.end - oa) / da;
                near = max(near, min(t0, t1));
                last = min(last, max(t0, t1));
            }
            // Within the radius: |op + t dp|² ≤ r², op and dp across the axis.
            float3 op = o - oa * c.axis, dp = direction - da * c.axis;
            float a = dot(dp, dp), b = dot(op, dp), k = dot(op, op) - c.radius * c.radius;
            if (a < 1e-12) {
                if (k > 0) continue;
            } else {
                float discriminant = b * b - a * k;
                if (discriminant < 0) continue;
                float root = sqrt(discriminant);
                near = max(near, (-b - root) / a);
                last = min(last, (-b + root) / a);
            }
            touches = near <= last;
        }
    }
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
    float2 turn;          // `inStudio`'s: about +Y, then about +Z
    float levels;
    // The lamps (step 13a, `StudioLamps`): alone at full size, blurred as `prefiltered`, and
    // their pixels with the running sum of their power, to pick one by it.
    texture2d<float> lampSource;
    texture2d<float> lampPrefiltered;
    const device uint *lampTexels;
    const device float *lampCumulative;
    uint lampCount;
    float lampPower;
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

// The sample dimension of the ray aimed at a lamp (step 13a); the lobe ray takes the next two,
// and the roulette deciding whether to trace the aimed ray the third.
constant uint lampDimension = 4;
// A metal surface works out the lamps' shadows every time when the lamps give at least this
// share of its blurred reflection; below, with a chance in proportion (a first guess, step 13a).
constant float lampRouletteShare = 0.1;
// Below this share the lamps' shadows are left out: at most 0.1% of the light, and a sample is
// counted at most 100 times.
constant float lampNeglectedShare = 0.001;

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
    if (dimension == lampDimension) {
        // The ray aimed at a lamp: the Halton points of bases 2 and 3, evenly spread like R2 but
        // not in step with it (R2 here too tied this ray to the reflection's and gave more grain).
        uint bits = reverse_bits(i);
        float x = float(bits >> 8) / 16777216.0;
        float y = 0, f = 1.0 / 3;
        for (uint k = i; k > 0; k /= 3, f /= 3) y += f * float(k % 3);
        float2 shift = float2(h & 0xffffu, h >> 16) / 65536.0;
        return fract(float2(x, y) + shift);
    }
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

// --- The lamps' shadows (step 13a) --------------------------------------------------------------
//
// The studio is split into its lamps and the rest (`StudioLamps`). Blocked light from the rest
// is taken away as before (rays drawn round the surface's own reflection or its cosine, read
// from the rest blurred), which suits light that is smooth. The lamps are small and bright: a
// ray drawn round a reflection rarely meets one, so their shadows are found by rays aimed at
// them, picked in proportion to their power, combined with the rays drawn from the surface's
// lobe by multiple importance sampling (Veach and Guibas, 1995, balance heuristic) so neither a
// small lamp nor a polished surface makes speckles. Where nothing is in the way, nothing is
// taken away, so open faces keep the noise-free studio light; where every ray is blocked, the
// lamps' share taken away averages to their blurred light, so closed gaps stay dark.

static float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// The rest of the studio (all but the lamps), blurred as `blurredStudio`.
static float3 blurredRest(Studio studio, float3 direction, float lod) {
    constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float2 uv = equirectFromDirection(inStudio(direction, studio.turn));
    return studio.prefiltered.sample(environment, uv, level(lod)).rgb
         - studio.lampPrefiltered.sample(environment, uv, level(lod)).rgb;
}

// The lamps' light along a direction, unblurred: the pixel it falls in, as they are picked.
static float3 lampLight(Studio studio, float3 direction) {
    float2 uv = equirectFromDirection(inStudio(direction, studio.turn));
    uint w = studio.lampSource.get_width(), h = studio.lampSource.get_height();
    uint2 texel = min(uint2(uv * float2(w, h)), uint2(w - 1, h - 1));
    return studio.lampSource.read(texel).rgb;
}

// The density (per steradian) with which `lampDirection` picks a direction: its lamp luminance
// over the lamps' power.
static float lampDensity(Studio studio, float3 direction) {
    return luminance(lampLight(studio, direction)) / studio.lampPower;
}

// A direction towards a lamp: u.x picks a lamp pixel by its power (binary search of the running
// sum) and, rescaled within the pixel's share, places it across the pixel with u.y.
static float3 lampDirection(Studio studio, float2 u) {
    uint low = 0, high = studio.lampCount - 1;
    while (low < high) {
        uint middle = (low + high) / 2;
        if (studio.lampCumulative[middle] > u.x) high = middle; else low = middle + 1;
    }
    float before = low == 0 ? 0 : studio.lampCumulative[low - 1];
    float across = clamp((u.x - before) / max(studio.lampCumulative[low] - before, 1e-12), 0.0, 0.9999);
    uint texel = studio.lampTexels[low];
    uint w = studio.lampSource.get_width(), h = studio.lampSource.get_height();
    float2 uv = (float2(texel % w, texel / w) + float2(across, u.y)) / float2(w, h);
    return fromStudio(directionFromEquirect(uv), studio.turn);  // turned back into the world
}

// GGX's distribution of normals at h, roughness a (= perceptual²), round n, as Filament writes it.
static float ggxDistribution(float3 h, float3 n, float a) {
    float a2 = max(a * a, 1e-8), NoH = clamp(dot(n, h), 0.0, 1.0);
    float k = max(NoH * NoH * (a2 - 1) + 1, a2);  // a² at its least, h on n
    return a2 / (M_PI_F * k * k);
}

// The mean of max(n·l, 0) over reflected directions l whose half-vectors are drawn from GGX of
// roughness a round n, seen head-on (v = n), as the studio was blurred (`Environment.metal`
// counts only n·l > 0). With u uniform, (n·h)² = (1 − u) / (1 + k u), k = a² − 1
// (`ggxHalfVector`), and n·l = 2 (n·h)² − 1 is positive for u < u0 = 1 / (1 + a²), so the mean
// is 2 ∫₀^u0 (1 − u) / (1 + k u) du − u0, the integral being −u0 / k + (k + 1) / k² ln(1 + k u0).
// Near k = 0 that loses every digit to cancellation, so there the first terms of its series are
// used, ∫₀^u0 (1 − u)(1 − k u) du.
static float lobeMeanCosine(float a) {
    float a2 = max(a * a, 1e-6);
    float k = a2 - 1, u0 = 1 / (1 + a2);
    float integral = abs(k) < 1e-2
        ? u0 - u0 * u0 / 2 - k * (u0 * u0 / 2 - u0 * u0 * u0 / 3)
        : -u0 / k + (k + 1) / (k * k) * log(1 + k * u0);
    return max(2 * integral - u0, 1e-3);
}

// The density of direction l when a half-vector is drawn from GGX of roughness a round the
// mirror direction r (`ggxHalfVector`) and r reflected about it, seen head-on (v = r): D(h) / 4.
static float reflectionLobeDensity(float3 l, float3 r, float a) {
    // l straight against r has no half-vector (normalizing nothing is not-a-number, which a
    // blocked ray towards a lamp behind the reflection gave in the window); GGX gives it no weight.
    float3 sum = l + r;
    if (dot(sum, sum) < 1e-8) return 0;
    return ggxDistribution(normalize(sum), r, a) / 4;
}

// How the studio blurred for roughness a weighs direction l round the mirror direction r: that
// density, each direction weighted by its cosine to r over the lobe's mean cosine, as Karis's
// prefiltering averages it (`Environment.metal`). Its integral against the lamps' light is their
// blurred light along r.
static float reflectionKernel(float3 l, float3 r, float a) {
    return reflectionLobeDensity(l, r, a) * max(dot(l, r), 0.0) / lobeMeanCosine(a);
}

// The weight the blurred studio actually gives direction l at level `lod`: it is read between
// two stored levels (roughness level / (levels − 1)), so the weight is the same blend of their
// two kernels; the exact roughness's kernel put the lamps' share taken away off from what the
// studio gives, and closed gaps went below zero (black, or blue on gilt). Level 0 is the
// unblurred studio, a single direction, left out here: `mirrorShare` gives its part.
static float blurKernel(float3 l, float3 r, float lod, float levels) {
    float low = floor(lod), f = lod - low;
    float k = 0;
    if (low > 0) {
        float rough = low / (levels - 1);
        k += (1 - f) * reflectionKernel(l, r, rough * rough);
    }
    if (f > 0 && low + 1 <= levels - 1) {
        float rough = (low + 1) / (levels - 1);
        k += f * reflectionKernel(l, r, rough * rough);
    }
    return k;
}

// The share of the blurred studio at `lod` that is level 0, the mirror direction alone.
static float mirrorShare(float lod) {
    return lod < 1 ? 1 - lod : 0;
}

// The two stored levels the studio is read between at `lod`, as GGX roughness a (perceptual²)
// and weight; a weight of 0 for level 0 (left to `mirrorShare`) or past the last level.
struct BlurLevels {
    float2 a;
    float2 weight;
};

static BlurLevels blurLevels(float lod, float levels) {
    float low = floor(lod), f = lod - low;
    float roughLow = low / (levels - 1), roughHigh = (low + 1) / (levels - 1);
    BlurLevels b;
    b.a = float2(roughLow * roughLow, roughHigh * roughHigh);
    b.weight = float2(low > 0 ? 1 - f : 0, low + 1 <= levels - 1 ? f : 0);
    return b;
}

// The density of a direction drawn from those levels' lobes in proportion to their weights
// (`blurDirection`): ray tracing's other chance of the directions `lampDirection` picks.
static float blurDensity(float3 l, float3 r, BlurLevels b) {
    float total = b.weight.x + b.weight.y;
    if (total <= 0) return 0;
    return (b.weight.x * reflectionLobeDensity(l, r, b.a.x) + b.weight.y * reflectionLobeDensity(l, r, b.a.y)) / total;
}

// A direction drawn from one of the two levels' lobes, picked by its weight with `pick`.
static float3 blurDirection(float2 u, float pick, float3 r, BlurLevels b) {
    float total = b.weight.x + b.weight.y;
    float a = pick * total < b.weight.x ? b.a.x : b.a.y;
    return reflect(-r, ggxHalfVector(u, a, r));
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
static float3 tracePath(Surface first, uint sampleIndex, uint2 pixel, Studio studio, bool tracesReflections,
                        instance_acceleration_structure scene,
                        const device InstanceData *instances, const device MeshReference *meshes,
                        thread bool &untraceable, thread MovingParts &moving) {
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
        bool clear = isClear(s.absorption);
        float a = s.roughness * s.roughness;
        // The lamps' shadows (above) on the visible surface; deeper in a path, and on a clear
        // part, the whole studio is taken as one, as before step 13a.
        bool lamps = bounce == 0 && !clear && studio.lampCount > 0;
        // Most of a metal surface's reflection faces no lamp, and the lamps' blurred light along
        // it says at once how much they could take away. Where that is a small share of its
        // open light, the lamps' shadows are worked out only now and then, counted for more when
        // they are (Russian roulette, Arvo and Kirk 1990): unbiased, a little more grain there,
        // and no aimed ray or lamp look-ups for most of the plates. A diffuse surface (the dial)
        // always works them out.
        float lampWeight = 1;
        bool tracesLamps = lamps;
        if (lamps && !any(s.diffuse > 0)) {
            constexpr sampler environment(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
            float2 uv = equirectFromDirection(inStudio(mirror, studio.turn));
            float lampShare = luminance(studio.lampPrefiltered.sample(environment, uv, level(lod)).rgb)
                            / max(luminance(studio.prefiltered.sample(environment, uv, level(lod)).rgb), 1e-6);
            // Under `lampNeglectedShare`, never: the shadow left out is under that share of the
            // light, and a rarer chance would count a sample so many times that it overflows the
            // window's half floats.
            float chance = lampShare < lampNeglectedShare ? 0 : min(1.0, lampShare / lampRouletteShare);
            tracesLamps = chance > 0 && samplePoint(sampleIndex, pixel, lampDimension + 3).x < chance;
            lampWeight = 1 / max(chance, lampNeglectedShare / lampRouletteShare);
        }
        // One ray aimed at a lamp, shared by the diffuse and the reflected light.
        float3 lampRay = 0;
        bool lampBlocked = false;
        float lampRayDensity = 1;
        if (tracesLamps) {
            lampRay = lampDirection(studio, samplePoint(sampleIndex, pixel, lampDimension));
            lampRayDensity = lampDensity(studio, lampRay);
            if (dot(lampRay, n) > 0 && lampRayDensity > 0) {
                if (!isTraceable(origin, lampRay)) {
                    untraceable = true;
                    break;
                }
                lampBlocked = blocked.intersect(ray(origin, lampRay, 0, INFINITY), scene, opaqueParts).type
                    != intersection_type::none;
                moving.test(origin, lampRay, INFINITY);
            }
        }

        if (any(s.diffuse > 0)) {
            float3 diffuseLight = irradiance(inStudio(n, studio.turn), studio.irradianceTerms);
            float3 l = cosineDirection(samplePoint(sampleIndex, pixel, 2 * bounce), n);
            if (!isTraceable(origin, l)) {
                untraceable = true;
                break;
            }
            ray r(origin, l, 0, INFINITY);
            moving.test(origin, l, INFINITY);
            if (blocked.intersect(r, scene, opaqueParts).type != intersection_type::none) {
                if (lamps) {
                    // The rest, as before, and the lamps' share by this ray (weighted against the
                    // aimed ray's chance of the same direction).
                    float cosine = max(dot(l, n), 0.0) / M_PI_F;
                    diffuseLight -= blurredRest(studio, l, blockedLightLevel)
                                  + lampLight(studio, l) * cosine / max(cosine + lampDensity(studio, l), 1e-8);
                } else {
                    diffuseLight -= blurredStudio(studio, l, blockedLightLevel);
                }
            }
            if (lampBlocked) {
                float cosine = max(dot(lampRay, n), 0.0) / M_PI_F;
                diffuseLight -= lampLight(studio, lampRay) * cosine / (cosine + lampRayDensity);
            }
            light += throughput * s.diffuse * (1 - reflected) * diffuseLight;
        }

        float3 weight = reflected * specular.energyCompensation;
        if (tracesLamps) {
            // The lamps' share of the reflection that is blocked: by a ray drawn from the lobe
            // the studio was blurred with (traced only if it meets a lamp), and by the aimed ray.
            float3 blockedLamps = 0;
            BlurLevels levels = blurLevels(lod, studio.levels);
            float3 l1 = blurDirection(samplePoint(sampleIndex, pixel, 5), samplePoint(sampleIndex, pixel, 6).x,
                                      mirror, levels);
            float3 lamp1 = lampLight(studio, l1);
            if (levels.weight.x + levels.weight.y > 0 && dot(l1, n) > 0 && any(lamp1 > 0)) {
                if (!isTraceable(origin, l1)) {
                    untraceable = true;
                    break;
                }
                moving.test(origin, l1, INFINITY);
                if (blocked.intersect(ray(origin, l1, 0, INFINITY), scene, opaqueParts).type
                    != intersection_type::none) {
                    float p1 = blurDensity(l1, mirror, levels);
                    blockedLamps += lamp1 * blurKernel(l1, mirror, lod, studio.levels) / (p1 + lampDensity(studio, l1));
                }
            }
            if (lampBlocked) {
                float p1 = blurDensity(lampRay, mirror, levels);
                blockedLamps += lampLight(studio, lampRay) * blurKernel(lampRay, mirror, lod, studio.levels)
                              / (p1 + lampRayDensity);
            }
            // The unblurred share (a polished surface): one ray along the mirror direction.
            float share = mirrorShare(lod);
            float3 mirrored = share > 0 ? lampLight(studio, mirror) : float3(0);
            if (any(mirrored > 0) && dot(mirror, n) > 0) {
                if (!isTraceable(origin, mirror)) {
                    untraceable = true;
                    break;
                }
                moving.test(origin, mirror, INFINITY);
                if (blocked.intersect(ray(origin, mirror, 0, INFINITY), scene, opaqueParts).type
                    != intersection_type::none) {
                    blockedLamps += share * mirrored;
                }
            }
            light -= throughput * weight * lampWeight * blockedLamps;
        }
        float2 u = samplePoint(sampleIndex, pixel, 2 * bounce + 1);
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
        if (!below) moving.test(origin, l, leaves ? INFINITY : hit.distance);
        // With the lamps split off, the open studio is counted whole and a blocked reflection
        // takes away only the rest; the lamps' share was taken away above.
        if (leaves || lamps) light += throughput * weight * blurredStudio(studio, mirror, lod);
        if (!leaves && lamps) light -= throughput * weight * blurredRest(studio, mirror, lod);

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
            moving.test(p.origin, p.direction,
                        beyond.type == intersection_type::none ? INFINITY : beyond.distance);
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
        // Lighting → Ray Tracing → Shadows: the part met darkens but isn't lit.
        if (!tracesReflections) break;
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
                             texture2d<float> lampSource [[texture(9)]],
                             texture2d<float> lampPrefiltered [[texture(10)]],
                             const device uint *lampTexels [[buffer(6)]],
                             const device float *lampCumulative [[buffer(7)]],
                             const device SweptCylinder *movingCylinders [[buffer(8)]],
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
    Studio studio = { prefiltered, dfgTable, irradianceTerms, float2(trace.environmentTurn, trace.lightTurn), trace.prefilteredLevels,
                      lampSource, lampPrefiltered, lampTexels, lampCumulative, trace.lampCount, trace.lampPower };
    float3 exact = studioOnlyLight(s, studio);
    // Only the accumulation reads which pixels see moving parts; a still tests none.
    MovingParts moving = { movingCylinders, trace.writesStudioLight ? trace.movingCount : 0, false };
    moving.test(s.position, s.normal, 0);  // the visible surface itself in a moving part's space

    // A path that comes out infinite or not-a-number, or would have traced a ray that isn't
    // traceable, is dropped and counted in `badPaths` (step 12-3): its place is taken by the
    // noise-free studio light, which a path with nothing in its way gives anyway (dark if that
    // isn't finite either). One such path once spread as green patches through the accumulation.
    float3 replacement = isFinite(exact) ? exact : float3(0);
    float3 sum = 0;
    for (uint i = trace.firstSample; i < trace.firstSample + trace.sampleCount; i++) {
        bool untraceable = false;
        float3 path = tracePath(s, i + trace.sequenceOffset, pixel, studio, trace.tracesReflections != 0, scene,
                                instances, meshes, untraceable, moving);
        if (untraceable || !isFinite(path)) {
            atomic_fetch_add_explicit(badPaths, 1, memory_order_relaxed);
            path = replacement;
        }
        sum += path;
    }
    // Alpha 0: a path crossed a moving part.
    if (trace.writesStudioLight) studioLight.write(float4(exact, moving.touches ? 0 : 1), pixel);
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
    LAYOUT_FIELD(TraceUniforms, lightTurn);
    LAYOUT_FIELD(TraceUniforms, prefilteredLevels);
    LAYOUT_FIELD(TraceUniforms, firstSample);
    LAYOUT_FIELD(TraceUniforms, sampleCount);
    LAYOUT_FIELD(TraceUniforms, totalSamples);
    LAYOUT_FIELD(TraceUniforms, sequenceOffset);
    LAYOUT_FIELD(TraceUniforms, fillsBackground);
    LAYOUT_FIELD(TraceUniforms, writesStudioLight);
    LAYOUT_FIELD(TraceUniforms, tracesReflections);
    LAYOUT_FIELD(TraceUniforms, lampCount);
    LAYOUT_FIELD(TraceUniforms, lampPower);
    LAYOUT_FIELD(TraceUniforms, movingCount);
    LAYOUT_FIELD(TraceUniforms, background);
    LAYOUT_SIZE(SweptCylinder);
    LAYOUT_FIELD(SweptCylinder, base);
    LAYOUT_FIELD(SweptCylinder, radius);
    LAYOUT_FIELD(SweptCylinder, axis);
    LAYOUT_FIELD(SweptCylinder, start);
    LAYOUT_FIELD(SweptCylinder, end);
    out[n++] = opaqueParts;
}

// For `SampleSequenceTests`: path `first + n`'s first-dimension point for one pixel, so a test
// can check the sequence still spreads its points this far into a window's run.
kernel void samplePointsForTest(device float2 *out [[buffer(0)]], constant uint &first [[buffer(1)]],
                                uint n [[thread_position_in_grid]]) {
    out[n] = samplePoint(first + n, uint2(0), 0);
}

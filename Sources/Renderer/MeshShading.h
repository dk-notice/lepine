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
    float environmentTurn;   // radians the studio is turned about +Y (its set place, step 7a)
    float lightTurn;         // radians it is then turned about +Z, the movement's axis (step 15)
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
    float filmThickness;     // nanometers of oxide on blued steel; 0: none (step 7c-2)
    metal::float2 finishCenter; // circular graining's center, in the part's own frame
    metal::float3 absorption; // per mm, linear RGB; nonzero: clear to the ray tracing (step 7c-3)
    float fluorescence;       // clear parts: share of absorbed green and blue given back as red
};

struct Fragment {
    float4 position [[position]];
    metal::float3 worldPosition;
    metal::float3 normal;
    metal::float3 objectPosition; // in the part's own frame, where its finish is laid out
    metal::float3 objectNormal;
};

// A world direction in the studio's own frame. The studio is turned `turn.x` about +Y (its set
// place, `FrameRenderer.environmentTurn`), then `turn.y` about +Z, the movement's axis (the
// moving light, step 15), so the second turn is undone first. At turn.y = 0 the first step leaves
// d exactly as it was. Swift's copy: `StudioTurn`.
static inline metal::float3 inStudio(metal::float3 d, metal::float2 turn) {
    float cz = metal::cos(turn.y), sz = metal::sin(turn.y);
    d = metal::float3(cz * d.x + sz * d.y, -sz * d.x + cz * d.y, d.z);
    float c = metal::cos(turn.x), s = metal::sin(turn.x);
    return metal::float3(c * d.x - s * d.z, d.y, s * d.x + c * d.z);
}

// A direction in the studio's own frame back in the world: `inStudio` undone.
static inline metal::float3 fromStudio(metal::float3 d, metal::float2 turn) {
    float c = metal::cos(turn.x), s = metal::sin(turn.x);
    d = metal::float3(c * d.x + s * d.z, d.y, -s * d.x + c * d.z);
    float cz = metal::cos(turn.y), sz = metal::sin(turn.y);
    return metal::float3(cz * d.x - sz * d.y, sz * d.x + cz * d.y, d.z);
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

// Geometric specular antialiasing (step 7d-1): where the normal turns quickly across a pixel (a
// pinion's flank, a screw head's rim), the pixel covers many reflection directions, and the
// highlight of one of them makes it sparkle as the part moves. Widening the highlight by the
// normal's spread over the pixel calms it. Kaplanyan, Hill, Patney and Lefohn ("Filtering
// distributions of normals for shading antialiasing", HPG 2016) and Tokuyoshi and Kaplanyan
// (2019), in Filament's form with its defaults (screen-space variance 0.15, threshold 0.2).
// Fragment functions only (screen derivatives); flat faces keep their roughness exactly.
static inline float filteredRoughness(float perceptual, metal::float3 n) {
    metal::float3 du = metal::dfdx(n), dv = metal::dfdy(n);
    float variance = 0.15 * (metal::dot(du, du) + metal::dot(dv, dv));
    float kernelRoughness = metal::min(2 * variance, 0.2);
    float roughness = perceptual * perceptual;
    return metal::sqrt(metal::sqrt(metal::saturate(roughness * roughness + kernelRoughness)));
}

// Reflectance at normal incidence: from `reflectance` for a non-metal, the base color for a metal.
static inline metal::float3 specularColor(metal::float3 baseColor, float metallic, float reflectance) {
    return 0.16 * reflectance * reflectance * (1 - metallic) + baseColor * metallic;
}

// Whether light passes into a part (ruby, step 7c-3): `Material.isClear`'s rule, the only place
// the shaders decide it. Absorption is never negative (`Material.problems`), so any positive
// channel is the same as Swift's "not zero".
static inline bool isClear(metal::float3 absorption) {
    return metal::any(absorption > 0);
}

// The diffuse color: none for a metal.
static inline metal::float3 diffuseColor(metal::float3 baseColor, float metallic) {
    return (1 - metallic) * baseColor;
}

// --- Blued steel (step 7c-2) ------------------------------------------------------------------
//
// Blued steel is polished steel heated until a thin film of oxide (mostly magnetite, Fe3O4) grows
// on it. Light reflected from the film's top and from the steel beneath interferes, so some
// wavelengths cancel: in this model a film of about 60 nm reflects a deep blue (70 nm, teal). Seen
// at a slant, the two reflections' paths differ by less, so the color slides towards purple.
//
// The film's Fresnel term is Belcour and Barla's ("A Practical Extension to Microfacet Theory for
// the Modeling of Varying Iridescence", SIGGRAPH 2017), as glTF's KHR_materials_iridescence and
// the Khronos glTF Sample Viewer (iridescence.glsl) evaluate it: two orders of interference, summed
// over the spectrum in closed form by Gaussian fits of the CIE color-matching functions. Like them,
// the film is taken as clear and the steel's refractive index is worked out from its f0, and the
// result replaces the Fresnel term of the split sum, evaluated at the viewing angle.
//
// The film always lies on steel, so the steel's f0 is a constant here rather than the material's:
// the ray tracing reads f0 back from a half-float G-buffer, and the interference, a near-cancelling
// sum in the red, turns that rounding into visible differences (found in step 7c-2).

// Magnetite's refractive index, 2.42 (a single-value figure from mineral property tables; its
// absorption is left out, as in the glTF model).
constant float filmIndex = 2.42;
// Polished steel's f0 under the film: Material.steel (Filament's iron, sRGB 0.77, 0.78, 0.78) as
// linear RGB. Must match it.
constant metal::float3 steelUnderFilm = metal::float3(0.55422175, 0.5704816, 0.5704816);

static inline float schlick(float f0, float cosTheta) {
    return f0 + (1 - f0) * metal::pow(1 - cosTheta, 5.0);
}

static inline metal::float3 schlick(metal::float3 f0, float cosTheta) {
    return f0 + (1 - f0) * metal::pow(1 - cosTheta, 5.0);
}

// Light of optical path difference `opd` (nm) and phase shift `shift`, integrated against the
// eye's sensitivity: Belcour and Barla's Gaussian fit of the CIE 1931 functions, as linear sRGB.
static inline metal::float3 filmSensitivity(float opd, metal::float3 shift) {
    float phase = 2 * M_PI_F * opd * 1e-9;
    const metal::float3 value = metal::float3(5.4856e-13, 4.4201e-13, 5.2481e-13);
    const metal::float3 position = metal::float3(1.6810e+06, 1.7953e+06, 2.2084e+06);
    const metal::float3 variance = metal::float3(4.3278e+09, 9.3046e+09, 6.6121e+09);
    metal::float3 xyz = value * metal::sqrt(2 * M_PI_F * variance) * metal::cos(position * phase + shift)
        * metal::exp(-phase * phase * variance);
    xyz.x += 9.7470e-14 * metal::sqrt(2 * M_PI_F * 4.5282e+09) * metal::cos(2.2399e+06 * phase + shift.x)
        * metal::exp(-4.5282e+09 * phase * phase);
    xyz /= 1.0685e-7;
    const metal::float3x3 xyzToLinearSRGB = metal::float3x3(metal::float3(3.2404542, -0.9692660, 0.0556434),
                                                            metal::float3(-1.5371385, 1.8760108, -0.2040259),
                                                            metal::float3(-0.4985314, 0.0415560, 1.0572252));
    return xyzToLinearSRGB * xyz;
}

// The reflectance of steel under a clear film `thickness` nm thick, seen at cosine `cosTheta`
// from its normal, in air.
static inline metal::float3 filmReflectance(float thickness, float cosTheta) {
    float sinFilmSquared = (1 - cosTheta * cosTheta) / (filmIndex * filmIndex);
    float cosFilm = metal::sqrt(1 - sinFilmSquared);
    // Phase shifts on reflection as the Khronos sample viewer sets them for a film denser than
    // air: 0 at the film's top seen from outside, π from inside, π at the steel only if the
    // steel's index were the lower. Kept as theirs, since the thickness was chosen with them.
    float r12 = schlick(metal::pow((filmIndex - 1) / (filmIndex + 1), 2.0), cosTheta);
    float t121 = 1 - r12;
    float phi21 = M_PI_F;
    // Film to base.
    metal::float3 sqrtF0 = metal::sqrt(steelUnderFilm);
    metal::float3 baseIndex = (1 + sqrtF0) / (1 - sqrtF0);
    metal::float3 r23 = schlick(metal::pow((baseIndex - filmIndex) / (baseIndex + filmIndex), 2.0), cosFilm);
    metal::float3 phi23 = metal::select(metal::float3(0), metal::float3(M_PI_F), baseIndex < filmIndex);
    float opd = 2 * filmIndex * thickness * cosFilm;
    metal::float3 phi = phi21 + phi23;
    metal::float3 r123 = metal::clamp(r12 * r23, 1e-5, 0.9999);
    metal::float3 rs = t121 * t121 * r23 / (1 - r123);
    metal::float3 reflectance = r12 + rs;
    metal::float3 cm = rs - t121;
    for (int m = 1; m <= 2; m++) {
        cm *= metal::sqrt(r123);
        reflectance += cm * 2 * filmSensitivity(float(m) * opd, float(m) * phi);
    }
    return metal::max(reflectance, 0.0);
}

// How much of the studio a surface reflects towards the viewer, from the split-sum table `dfg`
// (Filament's multiple-scattering form: dfg.y is the reflection with a Fresnel term of 1).
struct SpecularWeight {
    metal::float3 reflected;          // the single-scattering part; the diffuse gets what's left
    metal::float3 energyCompensation; // Filament's factor for light scattered more than once
};

// With a film (blued steel), f0 is unused: the film lies on steel (`steelUnderFilm`).
static inline SpecularWeight specularWeight(metal::float3 f0, float filmThickness, metal::float2 dfg, float NoV) {
    SpecularWeight w;
    if (filmThickness > 0) {
        metal::float3 fresnel = filmReflectance(filmThickness, NoV);
        w.reflected = fresnel * dfg.y;
        w.energyCompensation = 1 + fresnel * (1 / dfg.y - 1);
    } else {
        w.reflected = metal::mix(dfg.xxx, dfg.yyy, f0);
        w.energyCompensation = 1 + f0 * (1 / dfg.y - 1);
    }
    return w;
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

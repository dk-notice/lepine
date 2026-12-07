// Whether a value is a real number, not infinite or not-a-number (step 12-3).
//
// The shaders are compiled with fast math (SwiftPM's default), under which the compiler may take
// `isnan` and `isinf` as always false and drop them. So the test reads the bits: a float is
// infinite or not-a-number exactly when its 8 exponent bits are all ones (IEEE 754).
#pragma once
#include <metal_stdlib>

static inline bool isFinite(float x) {
    return (as_type<uint>(x) & 0x7f800000u) != 0x7f800000u;
}

static inline bool isFinite(float3 c) {
    return isFinite(c.x) && isFinite(c.y) && isFinite(c.z);
}

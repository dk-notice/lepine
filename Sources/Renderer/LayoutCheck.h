// Layout checks (step 12-1): each shader file that defines a struct Swift fills in, or a constant
// Swift also holds, has a `layoutOf…` kernel that writes them into a buffer, so
// `LayoutCheckTests` can compare them with Swift's `MemoryLayout` and values. The twins are
// otherwise matched by hand, and a mismatch shows only as a wrong picture. Never used to draw.
//
// Each struct is written as its size (with trailing padding, as Swift's stride) followed by each
// field's offset, in the order the test lists them.
#pragma once
#include <metal_stdlib>

#define LAYOUT_SIZE(S) out[n++] = sizeof(S)
#define LAYOUT_FIELD(S, f) out[n++] = __builtin_offsetof(S, f)

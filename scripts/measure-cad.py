#!/usr/bin/env python3
"""Measure the going train and motion works from the GrabCAD model, so the numbers in Sources/Movement can be
re-checked.

Reads the VRML export of Steen Winther's "ETA 6497-1 complete watch movement" (ASSETS.md), which
holds each part as a separate triangle mesh in its assembled position. Prints, for each train
part: its axis in Lepine's frame, its height range, tip and root radius, number of teeth, and for
wheels the spokes, hub, rim and arbor hole. Nothing it reads or prints is committed as a mesh;
only the numbers go into the code, each with a comment naming this script.

    scripts/measure-cad.py            # needs reference/grabcad/ (not in git; see ASSETS.md)

Frames: the model's +Y is the arbor axis, pointing from the bridges towards the dial. Lepine's +Z
points the other way (dial towards back, CLAUDE.md "Units"), so Lepine (x, y, z) = model
(x, z, -y), which keeps the frame right-handed.

Standard library only. Takes a few seconds.
"""
import math
import pathlib
import re
import sys

MODEL = (pathlib.Path(__file__).resolve().parent.parent / "reference" / "grabcad"
         / "eta-6497-1-complete-watch-movement.snapshot.27" / "ETA 6497-1 Movement Corrected.wrl")

# The model's parts are unnamed; these are their positions in the export (0-based), identified
# by position, size and how they mesh. A wheel and the pinion on its arbor are separate parts,
# except the escape wheel, whose wheel, pinion and arbor are one part (split here by height).
#   name: (part index, model-Y range to keep, kind)
# The bounding box's center is the axis for parts with an even number of teeth; for the escape
# wheel (15 teeth) it is taken from the round pivot at the arbor's end instead (AXIS_FROM).
AXIS_FROM = {"escape pinion": (1.60, 2.11), "escape wheel": (1.60, 2.11)}
PARTS = {
    "barrel":          (56, (-0.46, 0.06), "solid"),   # the toothed end of the drum only
    "center pinion":   (29, (-0.90, 0.52), "solid"),
    "center wheel":    (49, (-1.14, -0.88), "wheel"),
    "third pinion":    (83, (-1.22, -0.60), "solid"),
    "third wheel":     (81, (0.38, 0.70), "wheel"),
    "fourth pinion":   (73, (0.14, 1.46), "solid"),
    "fourth wheel":    (70, (-0.16, 0.16), "wheel"),
    "escape pinion":   (69, (-0.72, 0.28), "solid"),
    "escape wheel":    (69, (1.24, 1.36), "wheel"),
}
# Arbors and the barrel drum: plain round parts, reported by radius and height only.
#   name: [(part index, model-Y range to keep), ...]
EVERYTHING = (-99, 99)
ROUND = {
    "barrel drum and cover": [(56, (0.06, 99)), (72, EVERYTHING)],   # 56 below its teeth only
    "center arbor": [(45, EVERYTHING), (62, EVERYTHING)],
    "third arbor": [(82, EVERYTHING)],
    "fourth arbor": [(59, EVERYTHING), (61, EVERYTHING)],
}


def load(path):
    text = path.read_text(encoding="latin-1")
    text = text.replace("Shape { #", "\x00")
    text = re.sub(r"#[^\n]*", "", text)
    bodies = []
    for shape in text.split("\x00")[1:]:
        coords = re.search(r"point\s*\[(.*?)\]", shape, re.S).group(1)
        n = [float(v) for v in re.findall(r"-?[\d.]+(?:[eE][-+]?\d+)?", coords)]
        points = list(zip(n[0::3], n[1::3], n[2::3]))
        index = [int(v) for v in re.findall(r"-?\d+", re.search(r"coordIndex\s*\[(.*?)\]", shape, re.S).group(1))]
        tris, cur = [], []
        for k in index:
            if k < 0:
                tris.append(cur[:3])
                cur = []
            else:
                cur.append(k)
        bodies.append((points, tris))
    return bodies


def axis(points):
    """Center of the bounding box in the model's XZ plane: every part measured here is round."""
    xs = [p[0] for p in points]
    zs = [p[2] for p in points]
    return (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2


def face_triangles(points, tris, y):
    """The triangles lying flat at height y, as 2D (x, z) triangles: one face of a flat part."""
    out = []
    for t in tris:
        p = [points[k] for k in t]
        if all(abs(q[1] - y) < 1e-4 for q in p):
            out.append([(q[0], q[2]) for q in p])
    return out


def inside(tris2d, x, z):
    for (ax, az), (bx, bz), (cx, cz) in tris2d:
        d1 = (x - bx) * (az - bz) - (ax - bx) * (z - bz)
        d2 = (x - cx) * (bz - cz) - (bx - cx) * (z - cz)
        d3 = (x - ax) * (cz - az) - (cx - ax) * (z - az)
        neg = d1 < 0 or d2 < 0 or d3 < 0
        pos = d1 > 0 or d2 > 0 or d3 > 0
        if not (neg and pos):
            return True
    return False


def runs(flags):
    """Lengths of the runs of True in a circular list of flags."""
    if all(flags):
        return [len(flags)]
    start = flags.index(False)
    rolled = flags[start:] + flags[:start]
    out, n = [], 0
    for f in rolled + [False]:
        if f:
            n += 1
        elif n:
            out.append(n)
            n = 0
    return out


def measure(name, body, yrange, kind):
    points, tris = body
    keep = [p for p in points if yrange[0] <= p[1] <= yrange[1]]
    cx, cz = axis(keep)
    if name in AXIS_FROM:
        lo, hi = AXIS_FROM[name]
        cx, cz = axis([p for p in points if lo <= p[1] <= hi])
    ys = [p[1] for p in keep]
    # Measure on whichever flat face (top or bottom) has more of the outline: a collet or shoulder
    # can cover part of the other.
    top = max((min(ys), max(ys)), key=lambda y: sum(1 for p in keep if abs(p[1] - y) < 1e-4))
    face = face_triangles(points, tris, top)
    radii = [math.hypot(p[0] - cx, p[2] - cz) for p in keep if abs(p[1] - top) < 1e-4]
    tip = max(radii)

    # Circles in the outline (root, rim, hub, arbor hole) show up as radii shared by many
    # vertices of the face; the tooth flanks and tips spread over all radii.
    counts = {}
    for r in radii:
        counts[round(r, 3)] = counts.get(round(r, 3), 0) + 1
    circles = sorted(((r, n) for r, n in counts.items() if n >= 8), reverse=True)

    # Teeth: the face's vertices in the outer half of the tooth band, sorted by angle; a big
    # jump in angle is a gap between teeth.
    below_tip = [r for r, _ in circles if r < tip - 0.01]
    root = below_tip[0] if below_tip else min(radii)
    angles = sorted(math.atan2(p[2] - cz, p[0] - cx) for p in keep
                    if abs(p[1] - top) < 1e-4 and math.hypot(p[0] - cx, p[2] - cz) > (tip + root) / 2)
    gaps = [b - a for a, b in zip(angles, angles[1:])] + [angles[0] + 2 * math.pi - angles[-1]]
    teeth = sum(1 for g in gaps if g > 0.3 * max(gaps))

    z0, z1 = -max(ys), -min(ys)
    print(f"{name:15s} axis ({cx:8.4f}, {cz:8.4f})  z {z0:7.3f} .. {z1:7.3f}  thickness {z1 - z0:.3f}")
    print(f"{'':15s} tip r {tip:.4f}  root r {root:.4f}  teeth {teeth}")
    print(f"{'':15s} circles (r): " + ", ".join(f"{r:.3f}×{n}" for r, n in circles))
    if kind != "wheel":
        return

    # Spokes: walk round one circle between hub and rim and count the runs of material.
    steps = 1440
    r_mid = root * 0.6
    near = []
    for t in face:
        rs = [math.hypot(x - cx, z - cz) for x, z in t]
        if min(rs) - 0.05 <= r_mid <= max(rs):
            near.append(t)
    flags = [inside(near, cx + r_mid * math.cos(a), cz + r_mid * math.sin(a))
             for a in (2 * math.pi * i / steps for i in range(steps))]
    spokes = runs(flags)
    widths = [2 * r_mid * math.sin(math.pi * n / steps) for n in spokes]
    print(f"{'':15s} spokes {len(spokes)}, width at r {r_mid:.2f}: {min(widths):.3f}..{max(widths):.3f}")


def measure_round(name, bodies):
    pts = [p for b in bodies for p in b]
    cx, cz = axis(pts)
    r = max(math.hypot(p[0] - cx, p[2] - cz) for p in pts)
    ys = [p[1] for p in pts]
    print(f"{name:15s} axis ({cx:8.4f}, {cz:8.4f})  z {-max(ys):7.3f} .. {-min(ys):7.3f}  radius {r:.4f}")
    for b in bodies:
        ys = [p[1] for p in b]
        rr = max(math.hypot(p[0] - cx, p[2] - cz) for p in b)
        print(f"{'':15s}   part: z {-max(ys):7.3f} .. {-min(ys):7.3f}  radius {rr:.4f}")


# Motion works, under the main plate. Their faces sit at heights the generic `measure` can't pick
# apart (a wheel and its pinion share a face), so each is sliced by Lepine z instead.
#   name: (part index, Lepine z range, axis or None for the bounding-box center)
MOTION_WORKS = {
    "cannon pinion": (63, (-1.9, -1.41)),
    "minute wheel":  (31, (-1.85, -1.4)),
    "minute pinion": (31, (-2.29, -1.87)),
    "hour wheel":    (6, (-2.2, -1.9)),
}


def measure_motion_works(bodies):
    for name, (index, (z0, z1)) in MOTION_WORKS.items():
        points, tris = bodies[index]
        cx, cz = axis(points)
        keep = [p for p in points if z0 - 1e-3 <= -p[1] <= z1 + 1e-3]
        radii = [math.hypot(p[0] - cx, p[2] - cz) for p in keep]
        tip = max(radii)
        angles = sorted(math.atan2(p[2] - cz, p[0] - cx) for p, r in zip(keep, radii) if r > tip - 0.04)
        gaps = [b - a for a, b in zip(angles, angles[1:])] + [angles[0] + 2 * math.pi - angles[-1]]
        teeth = sum(1 for g in gaps if g > 0.3 * max(gaps))
        print(f"{name:15s} axis ({cx:8.4f}, {cz:8.4f})  z {z0:7.3f} .. {z1:7.3f}  tip r {tip:.4f}  teeth {teeth}")
    # The minute wheel's windows: runs of material round circles between hub and rim.
    points, tris = bodies[31]
    cx, cz = axis(points)
    face = face_triangles(points, tris, 1.4)
    for r in (1.3, 1.6, 1.9, 2.2, 2.5, 2.8):
        flags = [inside(face, cx + r * math.cos(a), cz + r * math.sin(a))
                 for a in (2 * math.pi * i / 720 for i in range(720))]
        spokes = runs(flags)
        print(f"{'minute wheel':15s} r {r:.1f}: {len(spokes)} runs of material, {[n / 2 for n in spokes]} degrees")
    # Pipes and the center arbor's dial end: outer radius at each flat height.
    for name, index in (("cannon pinion", 63), ("hour wheel", 6), ("center arbor", 62)):
        points = bodies[index][0]
        cx, cz = axis(points)
        for y in sorted({round(p[1], 2) for p in points}):
            rs = [math.hypot(p[0] - cx, p[2] - cz) for p in points if abs(p[1] - y) < 0.006]
            if len(rs) > 8:
                print(f"{name:15s} z {-y:6.2f}  radius {min(rs):.3f} .. {max(rs):.3f}")


def main():
    if not MODEL.exists():
        sys.exit(f"Not found: {MODEL}\nDownload the GrabCAD model first (ASSETS.md).")
    bodies = load(MODEL)
    print("Lepine frame: x, y = model x, z; z = -model y. Millimeters.\n")
    for name, (index, yrange, kind) in PARTS.items():
        measure(name, bodies[index], yrange, kind)
    print()
    for name, pieces in ROUND.items():
        measure_round(name, [[p for p in bodies[i][0] if lo <= p[1] <= hi] for i, (lo, hi) in pieces])
    print()
    measure_motion_works(bodies)


if __name__ == "__main__":
    main()

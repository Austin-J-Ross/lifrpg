"""Make the low-poly 3D body that marks aches, and write it for the app.

    pip install numpy
    python3 scripts/sculpt_body.py ios/LifeRPG/Resources/body.mesh

The body is 1.8 m tall, faces +z, and its own left side is +x. It is made of
tubes: rings of points joined by facets. A part is a run of rings, so borders
between parts follow facet edges. Only the left half is made; the right half
is its mirror image. Limbs start inside the body, which leaves no gaps.

File, little endian: "BODY", then counts of vertices and parts (UInt32 each).
Vertices are x, y, z (Int16, tenths of a millimetre), a normal (3 Int8) and a
shade (UInt8). Each part is a name length (UInt8), its UTF-8 name, a count of
indices (UInt32) and the indices (UInt16 each). Facets share no vertices, so
that each one is flat.
"""

import struct
import sys

import numpy as np


# Rounded shapes for the arms and legs. Rays from the bone find the skin.

def ellipsoid(p, center, radii):
    radii = np.array(radii)
    q = p - np.array(center)
    k0 = np.linalg.norm(q / radii, axis=-1)
    k1 = np.linalg.norm(q / radii**2, axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)


def capsule(p, a, b, ra, rb):
    a, b = np.array(a), np.array(b)
    along = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(p - a - along[..., None] * (b - a), axis=-1) - (ra + (rb - ra) * along)


def blend(shapes, k):
    total = shapes[0]
    for shape in shapes[1:]:
        h = np.maximum(k - np.abs(total - shape), 0) / k
        total = np.minimum(total, shape) - h * h * k / 4
    return total


SHOULDER, ELBOW, WRIST = (0.18, 1.42, -0.012), (0.262, 1.145, -0.022), (0.322, 0.88, 0.028)
HIP, KNEE, ANKLE = (0.092, 0.92, 0.0), (0.102, 0.5, 0.008), (0.106, 0.06, -0.022)


def arm(p):
    return blend([
        capsule(p, SHOULDER, ELBOW, 0.05, 0.036),
        capsule(p, ELBOW, WRIST, 0.037, 0.025),
        ellipsoid(p, (0.182, 1.405, -0.01), (0.066, 0.085, 0.064)),
        capsule(p, (0.218, 1.33, 0.012), (0.24, 1.24, 0.008), 0.04, 0.034),
        capsule(p, (0.22, 1.34, -0.034), (0.245, 1.25, -0.036), 0.036, 0.028),
        capsule(p, (0.276, 1.09, -0.012), (0.292, 1.0, 0.002), 0.041, 0.032),
    ], 0.03)


def leg(p):
    return blend([
        capsule(p, HIP, KNEE, 0.082, 0.049),
        capsule(p, KNEE, ANKLE, 0.047, 0.032),
        capsule(p, (0.107, 0.8, 0.03), (0.108, 0.63, 0.03), 0.06, 0.044),
        capsule(p, (0.092, 0.79, -0.032), (0.1, 0.62, -0.026), 0.06, 0.042),
        ellipsoid(p, (0.102, 0.503, 0.03), (0.036, 0.045, 0.032)),
        ellipsoid(p, (0.104, 0.375, -0.034), (0.05, 0.11, 0.044)),
    ], 0.03)


def tube(rings):
    """Facets between rings, as (ring index, column, triangle)."""
    out = []
    for n, (low, high) in enumerate(zip(rings, rings[1:])):
        count = len(low)
        for i in range(count):
            j = (i + 1) % count
            a, b, c, d = low[i], low[j], high[j], high[i]
            pair = [(a, b, c), (a, c, d)] if np.linalg.norm(a - c) <= np.linalg.norm(b - d) else [(a, b, d), (b, c, d)]
            out += [(n, i, np.array(t)) for t in pair]
    return [f for f in out if np.linalg.norm(np.cross(f[2][1] - f[2][0], f[2][2] - f[2][0])) > 1e-9]


def outward(facets):
    """Turn a closed tube, or half of one, the right side out."""
    volume = sum(np.dot(t[0], np.cross(t[1], t[2])) for _, _, t in facets)
    return facets if volume > 0 else [(n, i, t[::-1]) for n, i, t in facets]


def point(at, count):
    return [np.array(at, float)] * count


def slices(field, bone, heights, count):
    """Level rings around a bone, each point on the skin."""
    bone = np.array(bone)[np.argsort([b[1] for b in bone])]
    rings = []
    for y in heights:
        center = np.array([np.interp(y, bone[:, 1], bone[:, 0]), y, np.interp(y, bone[:, 1], bone[:, 2])])
        ring = []
        for angle in np.arange(count) * 2 * np.pi / count:
            way = np.array([np.cos(angle), 0, np.sin(angle)])
            low, high = 0.0, 0.2
            for _ in range(24):
                mid = (low + high) / 2
                low, high = (mid, high) if field(center + way * mid) < 0 else (low, mid)
            ring.append(center + way * max(low, 0.012))
        rings.append(ring)
    return rings


# The trunk and head: height, half width, depth to the front and to the back,
# how much the sides rise, and how much the front drops.
TRUNK = [
    ("hip", 0.830, 0.062, 0.050, 0.062, 0.000, 0.0),
    ("hip", 0.852, 0.176, 0.092, 0.094, 0.050, 0.0),
    ("hip", 0.925, 0.181, 0.097, 0.112, 0.018, 0.0),
    ("belly", 0.990, 0.166, 0.091, 0.102, 0.024, 0.0),
    ("belly", 1.070, 0.140, 0.086, 0.082, 0.010, 0.0),
    ("belly", 1.150, 0.139, 0.088, 0.080, 0.000, 0.0),
    ("chest", 1.225, 0.156, 0.094, 0.094, 0.000, 0.0),
    ("chest", 1.300, 0.174, 0.116, 0.108, 0.000, 0.0),
    ("chest", 1.385, 0.186, 0.114, 0.114, 0.000, 0.0),
    ("chest", 1.445, 0.192, 0.084, 0.102, 0.020, 0.0),
    ("neck", 1.490, 0.128, 0.056, 0.084, 0.006, 0.1),
    ("neck", 1.532, 0.068, 0.046, 0.068, 0.000, 0.1),
    ("neck", 1.570, 0.053, 0.044, 0.060, 0.000, 0.2),
    ("head", 1.612, 0.052, 0.056, 0.064, 0.000, 0.35),
    ("head", 1.628, 0.054, 0.088, 0.082, 0.000, 0.25),
    ("head", 1.660, 0.069, 0.092, 0.096, 0.000, 0.1),
    ("head", 1.695, 0.076, 0.092, 0.104, 0.000, 0.0),
    ("head", 1.725, 0.078, 0.093, 0.106, 0.000, 0.0),
    ("head", 1.762, 0.071, 0.078, 0.095, 0.000, 0.0),
    ("head", 1.790, 0.046, 0.046, 0.064, 0.000, 0.0),
]
FRONT = {"hip": "Left hip", "belly": "Belly", "chest": "Chest", "neck": "Neck", "head": "Head"}
BACK = {"hip": "Left glute", "belly": "Lower back", "chest": "Upper back", "neck": "Neck", "head": "Head"}
HALF = 10  # Columns from the middle of the back to the middle of the front.


def trunk():
    rings = [point((0, TRUNK[0][1], -0.005), HALF + 1)]
    for name, y, wide, front, back, rise, drop in TRUNK:
        ring = []
        for angle in np.linspace(-np.pi / 2, np.pi / 2, HALF + 1):
            c, s = abs(np.cos(angle)) ** 0.88, np.sign(np.sin(angle)) * abs(np.sin(angle)) ** 0.88
            if abs(angle) > 1.57:
                c = 0
            z = s * (front if s > 0 else back)
            ring.append(np.array([wide * c, y + rise * c * c - drop * z, z - 0.005]))
        if y == 1.695:  # A plain wedge for the nose shows which way it faces.
            ring[-1] = ring[-1] + (0, -0.012, 0.014)
        rings.append(ring)
    rings.append(point((0, 1.803, -0.012), HALF + 1))
    facets = outward([f for f in tube(rings) if f[1] < HALF])
    names = ["hip"] + [row[0] for row in TRUNK]
    return [((BACK if i < HALF // 2 else FRONT)[names[n]], t) for n, i, t in facets]


def ellipse(center, wide, deep, count):
    angles = np.arange(count) * 2 * np.pi / count
    return [np.array(center) + (wide * np.cos(a), 0, deep * np.sin(a)) for a in angles]


def left_arm():
    count = 10
    heights = [1.462, 1.435, 1.39, 1.335, 1.27, 1.2, 1.145, 1.095, 1.04, 0.975, 0.93, 0.872]
    parts = ["shoulder"] * 4 + ["upper arm"] * 2 + ["elbow"] * 2 + ["forearm"] * 2 + ["wrist"] * 2
    rings = [point((0.16, 1.474, -0.012), count)] + slices(arm, [SHOULDER, ELBOW, WRIST], heights, count)
    palm = [((0.329, 0.838, 0.033), 0.021, 0.037), ((0.333, 0.79, 0.036), 0.021, 0.043),
            ((0.331, 0.74, 0.036), 0.017, 0.038), ((0.324, 0.705, 0.035), 0.010, 0.024)]
    rings += [ellipse(*ring, count) for ring in palm] + [point((0.321, 0.698, 0.035), count)]
    parts += ["hand"] * 5
    out = [("Left " + parts[n], t) for n, _, t in outward(tube(rings))]
    thumb = [((0.326, 0.852, 0.05), 0.014, 0.016), ((0.32, 0.815, 0.082), 0.013, 0.014), ((0.313, 0.775, 0.092), 0.009, 0.009)]
    rings = [point((0.326, 0.86, 0.045), 6)] + [ellipse(*ring, 6) for ring in thumb] + [point((0.311, 0.765, 0.093), 6)]
    return out + [("Left hand", t) for _, _, t in outward(tube(rings))]


def left_leg():
    count = 12
    heights = [0.93, 0.84, 0.75, 0.665, 0.575, 0.535, 0.5, 0.445, 0.375, 0.29, 0.205, 0.135, 0.09, 0.05]
    parts = ["thigh"] * 5 + ["knee"] * 3 + ["shin"] * 4 + ["ankle"] * 3
    behind = {"thigh": "hamstring", "shin": "calf"}
    rings = [point((0.092, 0.93, 0), count)] + slices(leg, [HIP, KNEE, ANKLE], heights, count) + [point((0.106, 0.05, -0.022), count)]
    out = []
    for n, i, t in outward(tube(rings)):
        out.append(("Left " + (parts[n] if i < count // 2 else behind.get(parts[n], parts[n])), t))
    # Rings from the heel to the toes: z, half width, height and middle.
    shape = [(-0.85, 0), (0.85, 0), (1, 0.35), (0.78, 0.78), (0.3, 1), (-0.3, 1), (-0.78, 0.78), (-1, 0.35)]
    steps = [(-0.078, 0.024, 0.045, 0.106), (-0.058, 0.035, 0.072, 0.106), (-0.015, 0.038, 0.094, 0.107), (0.03, 0.041, 0.078, 0.111),
             (0.08, 0.047, 0.05, 0.117), (0.125, 0.046, 0.034, 0.121), (0.152, 0.032, 0.022, 0.119)]
    rings = [[np.array([middle + x * wide, y * tall, z]) for x, y in shape] for z, wide, tall, middle in steps]
    rings = [point((0.106, 0.02, -0.082), 8)] + rings + [point((0.119, 0.01, 0.156), 8)]
    return out + [("Left foot", t) for _, _, t in outward(tube(rings))]


# Neighbouring parts differ a little in tone.
DARKER = ("Neck", "Belly", "Upper back", "glute", "upper arm", "forearm", "hand", "thigh", "calf", "ankle")


def sculpt():
    facets = trunk() + left_arm() + left_leg()
    facets += [(name.replace("Left", "Right"), t[::-1] * (-1, 1, 1)) for name, t in facets]
    parts = {}
    for name, corners in facets:
        parts.setdefault(name, []).append(corners)
    return parts


def write(path):
    parts = sculpt()
    vertices, tail = [], b""
    for name, facets in parts.items():
        first = len(vertices)
        shade = 210 if name.endswith(DARKER) else 255
        for t in facets:
            normal = np.cross(t[1] - t[0], t[2] - t[0])
            normal = np.round(normal / np.linalg.norm(normal) * 127).astype(int)
            vertices += [struct.pack("<3h3bB", *np.round(corner * 10000).astype(int), *normal, shade) for corner in t]
        tail += struct.pack("<B", len(name)) + name.encode() + struct.pack("<I", len(vertices) - first)
        tail += np.arange(first, len(vertices), dtype="<u2").tobytes()
        print(f"{name:16} {len(facets):4} triangles")
    data = b"BODY" + struct.pack("<II", len(vertices), len(parts)) + b"".join(vertices) + tail
    with open(path, "wb") as file:
        file.write(data)
    print(len(parts), "parts,", len(vertices) // 3, "triangles,", len(data) // 1024, "KB")


if __name__ == "__main__":
    write(sys.argv[1])

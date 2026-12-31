"""Make the low-poly 3D body that marks aches, and write it for the app.

    pip install numpy
    python3 scripts/sculpt_body.py ios/LifeRPG/Resources/body.mesh

The body is 1.8 m tall, faces +z, and its own left side is +x. It is made of
tubes: rings of points joined by facets. A part is a run of rings, so borders
between parts follow facet edges, and a thin darker strip marks them. Only the
left half is made; the right half is its mirror image. The arms grow out of
openings in the chest and the legs out of the edge of the hips, point by
point, so the skin has no gaps. The feet and thumbs start inside the limbs.
Six organs sit inside the chest and belly, clear of the skin and each other.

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


SHOULDER, ELBOW, WRIST = (0.188, 1.42, -0.012), (0.262, 1.145, -0.022), (0.322, 0.88, 0.028)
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


def tube(rings, closed=True):
    """Facets between rings, as (ring index, column, triangle), facing out."""
    out = []
    for n, (low, high) in enumerate(zip(rings, rings[1:])):
        middle = (np.mean(low, axis=0) + np.mean(high, axis=0)) / 2
        for i in range(len(low) if closed else len(low) - 1):
            j = (i + 1) % len(low)
            a, b, c, d = low[i], low[j], high[j], high[i]
            pair = [(a, b, c), (a, c, d)] if np.linalg.norm(a - c) <= np.linalg.norm(b - d) else [(a, b, d), (b, c, d)]
            for t in map(np.array, pair):
                normal = np.cross(t[1] - t[0], t[2] - t[0])
                if np.linalg.norm(normal) > 1e-9:
                    out.append((n, i, t, normal @ (t.mean(axis=0) - middle)))
    turn = 1 if sum(f[3] for f in out) > 0 else -1
    return [(n, i, t[::turn]) for n, i, t, _ in out]


def point(at, count):
    return [np.array(at, float)] * count


def slices(field, bone, heights, angles, tilt=0.0):
    """Rings around a bone, each point on the skin. The first one can tilt."""
    bone = np.array(bone)[np.argsort([b[1] for b in bone])]
    rings = []
    for n, y in enumerate(heights):
        center = np.array([np.interp(y, bone[:, 1], bone[:, 0]), y, np.interp(y, bone[:, 1], bone[:, 2])])
        ring = []
        for angle in angles:
            way = np.array([np.cos(angle), tilt * np.cos(angle) if n == 0 else 0, np.sin(angle)])
            low, high = 0.0, 0.2
            for _ in range(24):
                mid = (low + high) / 2
                low, high = (mid, high) if field(center + way * mid) < 0 else (low, mid)
            ring.append(center + way * max(low, 0.012))
        rings.append(ring)
    return rings


def around(count):
    return np.arange(count) * 2 * np.pi / count


# The trunk and head: height, half width, depth to the front and to the back,
# how much the sides rise, how much the front drops, and how boxy the front is.
TRUNK = [
    ("hip", 0.862, 0.170, 0.084, 0.098, 0.062, 0.0, 0.88),
    ("hip", 0.905, 0.172, 0.090, 0.112, 0.045, 0.0, 0.88),
    ("belly", 0.978, 0.156, 0.088, 0.096, 0.026, 0.0, 0.88),
    ("belly", 1.060, 0.130, 0.083, 0.076, 0.006, 0.0, 0.88),
    ("belly", 1.140, 0.129, 0.086, 0.076, 0.000, 0.0, 0.88),
    ("chest", 1.225, 0.152, 0.092, 0.094, 0.000, 0.0, 0.88),
    ("chest", 1.318, 0.182, 0.114, 0.111, 0.000, 0.0, 0.80),
    ("chest", 1.362, 0.191, 0.120, 0.115, 0.000, 0.0, 0.72),
    ("chest", 1.410, 0.194, 0.112, 0.112, 0.000, 0.0, 0.76),
    ("chest", 1.452, 0.178, 0.080, 0.100, 0.014, 0.0, 0.88),
    ("neck", 1.497, 0.112, 0.056, 0.082, 0.010, 0.1, 0.88),
    ("neck", 1.532, 0.066, 0.047, 0.066, 0.000, 0.15, 0.88),
    ("neck", 1.560, 0.056, 0.052, 0.062, 0.000, 0.25, 0.88),
    ("head", 1.590, 0.055, 0.062, 0.067, 0.000, 0.35, 0.88),
    ("head", 1.622, 0.054, 0.082, 0.084, 0.000, 0.2, 0.80),
    ("head", 1.652, 0.068, 0.091, 0.098, 0.000, 0.08, 0.84),
    ("head", 1.680, 0.074, 0.090, 0.104, 0.000, 0.0, 0.88),
    ("head", 1.706, 0.076, 0.087, 0.106, 0.000, 0.0, 0.84),
    ("head", 1.727, 0.078, 0.096, 0.107, 0.000, 0.0, 0.84),
    ("head", 1.762, 0.071, 0.083, 0.096, 0.000, 0.0, 0.88),
    ("head", 1.790, 0.046, 0.048, 0.064, 0.000, 0.0, 0.88),
]
FRONT = {"hip": "Left hip", "belly": "Belly", "chest": "Chest", "neck": "Neck", "head": "Head"}
BACK = {"hip": "Left glute", "belly": "Lower back", "chest": "Upper back", "neck": "Neck", "head": "Head"}
HALF = 10  # Columns from the middle of the back to the middle of the front.
SIDE = HALF // 2
OPENING = (6, 9)  # The arm grows out between these rings, a column either way.


def trunk():
    rings = []
    for name, y, wide, front, back, rise, drop, boxy in TRUNK:
        ring = []
        for i, angle in enumerate(np.linspace(-np.pi / 2, np.pi / 2, HALF + 1)):
            c = 0 if i in (0, HALF) else abs(np.cos(angle)) ** 0.88
            z = abs(np.sin(angle)) ** boxy * front if i > SIDE else -abs(np.sin(angle)) ** 0.88 * back
            ring.append(np.array([wide * c, y + rise * c * c - drop * z, z - 0.005]))
        rings.append(ring)
    rings[1][0][2] += 0.014  # A shallow dip between the glutes.
    rings[0][0][2] += 0.010
    nose = [row[1] for row in TRUNK].index(1.680)
    rings[nose][HALF] += (0, -0.008, 0.012)  # A small wedge shows which way it faces.
    facets = tube(rings + [point((0, 1.803, -0.012), HALF + 1)], closed=False)
    low, high = OPENING
    facets = [f for f in facets if not (low <= f[0] < high and f[1] in (SIDE - 1, SIDE))]
    return rings, [((BACK if i < SIDE else FRONT)[TRUNK[n][0]], t) for n, i, t in facets]


def ellipse(center, wide, deep, count):
    return [np.array(center) + (wide * np.cos(a), 0, deep * np.sin(a)) for a in around(count)]


def left_arm(chest):
    count, (low, high) = 10, OPENING
    front, back = SIDE + 1, SIDE - 1
    # From the top of the opening, down its front and up its back.
    opening = [chest[high][SIDE], chest[high][front], chest[high - 1][front], chest[low + 1][front], chest[low][front],
               chest[low][SIDE], chest[low][back], chest[low + 1][back], chest[high - 1][back], chest[high][back]]
    # The shoulder bends from sideways to down: middle, bend, reach out, in, and to the front.
    bends = [((0.214, 1.385, -0.007), 25, 0.062, 0.062, 0.050), ((0.226, 1.362, -0.009), 50, 0.062, 0.054, 0.057),
             ((0.236, 1.325, -0.010), 75, 0.052, 0.042, 0.056)]
    rings = [opening]
    for middle, bend, out, inward, deep in bends:
        up = np.array([np.sin(np.radians(bend)), np.cos(np.radians(bend)), 0])
        rings.append([np.array(middle) + up * np.cos(a) * (out if np.cos(a) > 0 else inward) + (0, 0, deep * np.sign(np.sin(a)) * abs(np.sin(a)) ** 0.65)
                      for a in around(count)])  # Boxy, like the opening.
    heights = [1.285, 1.21, 1.15, 1.095, 1.04, 0.975, 0.93, 0.872]
    parts = ["shoulder"] * 4 + ["upper arm"] * 2 + ["elbow"] * 2 + ["forearm"] * 2 + ["wrist"] * 2 + ["hand"] * 5
    palm = [((0.329, 0.838, 0.033), 0.021, 0.037), ((0.333, 0.79, 0.036), 0.021, 0.043),
            ((0.331, 0.74, 0.036), 0.017, 0.038), ((0.324, 0.705, 0.035), 0.010, 0.024)]
    aside = np.array([0.012, 0, 0])
    lower = slices(arm, [SHOULDER, ELBOW, WRIST], heights, around(count)) + [ellipse(*ring, count) for ring in palm]
    rings += [[p + aside for p in ring] for ring in lower + [point((0.321, 0.698, 0.035), count)]]
    out = [("Left " + parts[min(n, len(parts) - 1)], t) for n, _, t in tube(rings)]
    thumb = [((0.326, 0.852, 0.05), 0.014, 0.016), ((0.32, 0.815, 0.082), 0.013, 0.014), ((0.313, 0.775, 0.092), 0.009, 0.009)]
    rings = [point((0.326, 0.86, 0.045), 6)] + [ellipse(*ring, 6) for ring in thumb] + [point((0.311, 0.765, 0.093), 6)]
    return out, [("Left hand", t + aside) for _, _, t in tube(rings)]


def left_leg(hips):
    # Around the edge of the hip from back to front, then back between the legs.
    opening = hips[0] + [np.array([0, 0.838, 0.042]), np.array([0, 0.830, -0.005]), np.array([0, 0.838, -0.056])]
    count = len(opening)
    angles = (np.arange(count) - SIDE) * 2 * np.pi / count
    heights = [0.815, 0.745, 0.665, 0.575, 0.535, 0.5, 0.445, 0.375, 0.29, 0.205, 0.135, 0.09, 0.05]
    parts = ["thigh"] * 4 + ["knee"] * 3 + ["shin"] * 4 + ["ankle"] * 3
    behind = {"thigh": "hamstring", "shin": "calf"}
    rings = [opening] + slices(leg, [HIP, KNEE, ANKLE], heights, angles, tilt=0.4) + [point((0.106, 0.05, -0.022), count)]
    out = []
    for n, i, t in tube(rings):
        front = SIDE <= i < HALF + 2
        out.append(("Left " + (parts[n] if front else behind.get(parts[n], parts[n])), t))
    # Rings from the heel to the toes: z, half width, height and middle.
    shape = [(-0.85, 0), (0.85, 0), (1, 0.35), (0.78, 0.78), (0.3, 1), (-0.3, 1), (-0.78, 0.78), (-1, 0.35)]
    steps = [(-0.078, 0.024, 0.045, 0.106), (-0.058, 0.035, 0.072, 0.106), (-0.015, 0.038, 0.094, 0.107), (0.03, 0.041, 0.078, 0.111),
             (0.08, 0.047, 0.05, 0.117), (0.125, 0.046, 0.034, 0.121), (0.152, 0.032, 0.022, 0.119)]
    rings = [[np.array([middle + x * wide, y * tall, z]) for x, y in shape] for z, wide, tall, middle in steps]
    rings = [point((0.106, 0.02, -0.082), 8)] + rings + [point((0.119, 0.01, 0.156), 8)]
    return out, [("Left foot", t) for _, _, t in tube(rings)]


def pipe(path, sides, flat=1.0):
    """A closed tube along points (x, y, z, radius), flattened from front to back."""
    path = np.array(path, float)
    rings = [point(path[0][:3], sides)]
    for n, (x, y, z, radius) in enumerate(path):
        ahead = path[min(n + 1, len(path) - 1)][:3] - path[max(n - 1, 0)][:3]
        across = np.array([ahead[1], -ahead[0], 0]) / np.linalg.norm(ahead[:2])
        rings.append([np.array([x, y, z]) + radius * (across * np.cos(a) + np.array([0, 0, flat]) * np.sin(a)) for a in around(sides)])
    return [t for _, _, t in tube(rings + [point(path[-1][:3], sides)])]


def lung(side, rows):
    """Level rings: height, inner and outer edge, and depth."""
    rings = [[np.array([side * ((a + b) / 2 + (b - a) / 2 * np.cos(t)), y, deep * np.sin(t) - 0.004]) for t in around(8)]
             for y, a, b, deep in rows]
    caps = [point(np.mean(rings[0], axis=0) - (0, 0.004, 0), 8)], [point(np.mean(rings[-1], axis=0) + (0, 0.008, 0), 8)]
    return [t for _, _, t in tube(caps[0] + rings + caps[1])]


def organs():
    """Triangles by organ, each with a shade."""
    right = [(1.254, 0.056, 0.104, 0.036), (1.266, 0.046, 0.124, 0.056), (1.305, 0.041, 0.130, 0.064),
             (1.350, 0.038, 0.124, 0.060), (1.390, 0.036, 0.100, 0.046), (1.412, 0.042, 0.076, 0.026)]
    # The left lung leaves room for the heart.
    left = [(y, max(a, room), b, deep) for (y, a, b, deep), room in zip(right, (0.070, 0.068, 0.064, 0.054, 0.036, 0.042))]
    heart = pipe([(0.002, 1.398, 0.040, 0.010), (0.002, 1.374, 0.042, 0.010), (0.005, 1.356, 0.045, 0.029), (0.013, 1.326, 0.046, 0.033),
                  (0.028, 1.294, 0.046, 0.024), (0.041, 1.268, 0.046, 0.007)], 7, 0.85)
    heart += pipe([(0.018, 1.350, 0.046, 0.008), (0.030, 1.390, 0.040, 0.007)], 5)
    liver = pipe([(-0.106, 1.196, 0.010, 0.014), (-0.094, 1.200, 0.012, 0.029), (-0.055, 1.205, 0.016, 0.032),
                  (-0.015, 1.213, 0.022, 0.021), (0.018, 1.219, 0.026, 0.009)], 7, 1.25)
    stomach = pipe([(0.046, 1.241, 0.020, 0.006), (0.060, 1.226, 0.022, 0.016), (0.074, 1.203, 0.022, 0.025), (0.072, 1.177, 0.024, 0.024),
                    (0.053, 1.156, 0.026, 0.018), (0.030, 1.148, 0.028, 0.012), (0.016, 1.152, 0.028, 0.006)], 7)
    colon = pipe([(-0.066, 1.002, 0.036, 0.011), (-0.070, 1.030, 0.036, 0.012), (-0.070, 1.085, 0.036, 0.012), (-0.056, 1.109, 0.036, 0.012),
                  (0.000, 1.109, 0.038, 0.012), (0.056, 1.109, 0.036, 0.012), (0.070, 1.085, 0.036, 0.012), (0.070, 1.030, 0.036, 0.012),
                  (0.064, 1.002, 0.036, 0.011)], 6)
    coil = pipe([(-0.036, 1.084, 0.040, 0.0095), (0.036, 1.084, 0.040, 0.0095), (0.046, 1.073, 0.040, 0.0095), (0.036, 1.062, 0.040, 0.0095),
                 (-0.036, 1.062, 0.040, 0.0095), (-0.046, 1.051, 0.040, 0.0095), (-0.036, 1.040, 0.040, 0.0095), (0.036, 1.040, 0.040, 0.0095)], 5)
    bladder = pipe([(0, 0.988, 0.036, 0.011), (0, 0.997, 0.036, 0.023), (0, 1.011, 0.036, 0.026), (0, 1.021, 0.036, 0.014)], 7, 0.9)
    made = {"Lungs": [(t, LIGHT) for t in lung(1, left) + lung(-1, right)]}
    for name, facets in (("Heart", heart), ("Liver", liver), ("Stomach", stomach), ("Intestines", colon), ("Bladder", bladder)):
        made[name] = [(t, LIGHT) for t in facets]
    made["Intestines"] += [(t, DARK) for t in coil]
    return made


def inside(points, facets):
    """Which points a closed surface holds, by how far it winds around them."""
    turns = np.zeros(len(points))
    for t in facets:
        a, b, c = (corner - points for corner in t)
        la, lb, lc = (np.linalg.norm(v, axis=1) for v in (a, b, c))
        above = np.einsum("ij,ij->i", a, np.cross(b, c))
        below = la * lb * lc + np.einsum("ij,ij->i", a, b) * lc + np.einsum("ij,ij->i", b, c) * la + np.einsum("ij,ij->i", c, a) * lb
        turns += 2 * np.arctan2(above, below)
    return np.abs(turns) > 2 * np.pi


def samples(facets, spare=0.0):
    """Points all over a surface, pushed out by a little."""
    spots = np.array([(i, j, 4 - i - j) for i in range(5) for j in range(5 - i)]) / 4
    out = []
    for t in facets:
        normal = np.cross(t[1] - t[0], t[2] - t[0])
        out.append(spots @ t + spare * normal / np.linalg.norm(normal))
    return np.concatenate(out)


# Neighbouring parts differ a little in tone.
DARKER = ("Neck", "Belly", "Upper back", "glute", "upper arm", "forearm", "hand", "thigh", "calf", "ankle")
LIGHT, DARK, LINE = 255, 220, 95


def edges(t):
    return [tuple(sorted(tuple(np.round(t[n % 3], 5) + 0.0) for n in (k, k + 1))) for k in range(3)]


def mark(facets, width=0.005):
    """Shade the facets, with a darker strip along one side of each border."""
    owners = {}
    for name, t in facets:
        for edge in edges(t):
            owners.setdefault(edge, set()).add(name)
    out = []
    for name, t in facets:
        dark = name.endswith(DARKER)
        lines = []
        for edge in edges(t):
            others = owners[edge] - {name}
            split = not others and edge[0][0] == edge[1][0] == 0 and name.startswith("Left")
            lines.append(split or any(dark > other.endswith(DARKER) or dark == other.endswith(DARKER) and name > other
                                      for other in others))
        for k in range(3):
            if lines[k]:
                a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
                tall = np.linalg.norm(np.cross(b - a, c - a)) / np.linalg.norm(b - a)
                part = min(width / tall, 0.5)
                a2, b2 = a + (c - a) * part, b + (c - b) * part
                out += [(name, np.array([a, b, b2]), LINE), (name, np.array([a, b2, a2]), LINE)]
                t = np.roll(np.array([a2, b2, c]), k, axis=0)
        out.append((name, t, DARK if dark else LIGHT))
    return out


def mirror(facets):
    return facets + [(f[0].replace("Left", "Right"), f[1][::-1] * (-1, 1, 1)) + f[2:] for f in facets]


def sculpt():
    rings, body = trunk()
    arm_skin, thumb = left_arm(rings)
    leg_skin, foot = left_leg(rings)
    skin = body + arm_skin + leg_skin
    shared = {}
    for _, t in mirror(skin):
        for edge in edges(t):
            shared[edge] = shared.get(edge, 0) + 1
    holes = [edge for edge, count in shared.items() if count != 2]
    assert not holes, f"{len(holes)} edges are open, such as {holes[0]}"
    parts = {}
    for name, corners, shade in mirror(mark(skin + thumb + foot)):
        parts.setdefault(name, []).append((corners, shade))
    skin = [t for _, t in mirror(skin)]
    inner = organs()
    for name, facets in inner.items():
        spots = samples([t for t, _ in facets], 0.003)
        assert inside(spots, skin).all(), f"{name} comes too close to the skin"
        for other in inner:
            if other != name:
                assert not inside(spots, [t for t, _ in inner[other]]).any(), f"{name} cuts into {other}"
    return {**parts, **inner}


def write(path):
    parts = sculpt()
    vertices, tail = [], b""
    for name, facets in parts.items():
        first = len(vertices)
        for t, shade in facets:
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

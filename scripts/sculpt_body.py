"""Sculpt the 3D body that marks aches, and write it for the app.

    pip install numpy scikit-image fast-simplification
    python3 scripts/sculpt_body.py ios/LifeRPG/Resources/body.mesh

The body is a blend of ellipsoids and tapered capsules, 1.8 m tall. It faces
+z, and its own left side is +x. Every point belongs to the body part whose
seed is nearest, and a shallow groove is cut where two parts meet. Triangles
are split along those borders, so that a coloured part has a clean edge.

File, little endian: "BODY", then counts of vertices and parts (UInt32 each).
Vertices are x, y, z (Int16, tenths of a millimetre), a normal (3 Int8) and a
shade (UInt8). Each part is a name length (UInt8), its UTF-8 name, a count of
indices (UInt32) and the indices (UInt16 each).
"""

import struct
import sys

import fast_simplification
import numpy as np
from skimage import measure

STEP = 0.0056
TRIANGLES = 40000  # Before the borders are split.


def ellipsoid(p, center, radii):
    radii = np.array(radii)
    q = p - np.array(center)
    k0 = np.linalg.norm(q / radii, axis=-1)
    k1 = np.linalg.norm(q / radii**2, axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)


def capsule(p, a, b, ra, rb=None):
    a, b = np.array(a), np.array(b)
    rb = ra if rb is None else rb
    along = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(p - a - along[..., None] * (b - a), axis=-1) - (ra + (rb - ra) * along)


def blend(shapes, k):
    total = shapes[0]
    for shape in shapes[1:]:
        h = np.maximum(k - np.abs(total - shape), 0) / k
        total = np.minimum(total, shape) - h * h * k / 4
    return total


def carve(body, hole, k):
    h = np.maximum(k - np.abs(body + hole), 0) / k
    return np.maximum(body, -hole) + h * h * k / 4


SHOULDER, ELBOW, WRIST = (0.188, 1.435, -0.012), (0.262, 1.145, -0.022), (0.318, 0.905, 0.022)
HIP, KNEE, ANKLE = (0.092, 0.92, 0.0), (0.102, 0.5, 0.008), (0.106, 0.088, -0.022)


def distance(points, apart=False):
    """Distance to the skin, or to the trunk and the arms apart from each other."""
    p = points.copy()
    p[..., 0] = np.abs(p[..., 0])
    head = blend([
        ellipsoid(p, (0, 1.705, -0.012), (0.074, 0.096, 0.092)),
        ellipsoid(p, (0, 1.645, 0.026), (0.053, 0.062, 0.062)),
        ellipsoid(p, (0.016, 1.606, 0.05), (0.028, 0.02, 0.026)),
        ellipsoid(p, (0.042, 1.662, 0.045), (0.024, 0.022, 0.028)),
        capsule(p, (0, 1.709, 0.075), (0.03, 1.712, 0.064), 0.009),
    ], 0.03)
    head = carve(head, ellipsoid(p, (0.031, 1.688, 0.096), (0.021, 0.013, 0.016)), 0.026)
    head = blend([head, capsule(p, (0, 1.695, 0.082), (0, 1.659, 0.096), 0.006, 0.0115)], 0.014)
    head = blend([head, capsule(p, (0, 1.632, 0.078), (0.014, 1.631, 0.074), 0.008, 0.006)], 0.012)
    head = blend([head, ellipsoid(p, (0.077, 1.676, -0.012), (0.01, 0.029, 0.018))], 0.01)
    neck = blend([
        capsule(p, (0, 1.49, -0.022), (0, 1.64, -0.018), 0.055, 0.049),
        capsule(p, (0.018, 1.478, 0.03), (0.046, 1.62, -0.022), 0.012, 0.012),
    ], 0.02)
    torso = blend([
        ellipsoid(p, (0, 1.315, -0.008), (0.152, 0.195, 0.102)),
        ellipsoid(p, (0, 1.1, 0.0), (0.132, 0.16, 0.086)),
        ellipsoid(p, (0, 0.965, -0.004), (0.148, 0.1, 0.094)),
        capsule(p, (0.02, 1.565, -0.035), (0.16, 1.468, -0.028), 0.036, 0.034),
        ellipsoid(p, (0.108, 1.27, -0.045), (0.062, 0.145, 0.056)),
    ], 0.05)
    torso = blend([
        torso,
        ellipsoid(p, (0.074, 1.385, 0.05), (0.086, 0.07, 0.038)),
        ellipsoid(p, (0.088, 1.395, -0.082), (0.066, 0.082, 0.032)),
        capsule(p, (0.034, 1.3, -0.092), (0.036, 1.03, -0.07), 0.024, 0.024),
        capsule(p, (0.02, 1.468, 0.04), (0.15, 1.476, 0.006), 0.011, 0.011),
        ellipsoid(p, (0.07, 0.925, -0.05), (0.08, 0.086, 0.062)),
    ], 0.04)
    torso = blend([torso, capsule(p, (0.032, 1.25, 0.066), (0.026, 1.0, 0.066), 0.024, 0.02)], 0.026)
    arm = blend([
        capsule(p, SHOULDER, ELBOW, 0.05, 0.037),
        capsule(p, ELBOW, WRIST, 0.039, 0.025),
        ellipsoid(p, (0.19, 1.418, -0.01), (0.057, 0.08, 0.058)),
        capsule(p, (0.216, 1.335, 0.014), (0.243, 1.225, 0.008), 0.036, 0.031),
        capsule(p, (0.218, 1.345, -0.036), (0.247, 1.235, -0.04), 0.034, 0.026),
        capsule(p, (0.276, 1.115, -0.01), (0.29, 1.02, 0.0), 0.037, 0.034),
        ellipsoid(p, (0.262, 1.14, -0.05), (0.02, 0.024, 0.016)),
    ], 0.034)
    hand = blend([
        capsule(p, WRIST, (0.327, 0.86, 0.03), 0.022, 0.021),
        ellipsoid(p, (0.329, 0.835, 0.034), (0.0175, 0.055, 0.043)),
        capsule(p, (0.322, 0.87, 0.055), (0.314, 0.825, 0.085), 0.015, 0.0125),
        capsule(p, (0.314, 0.825, 0.085), (0.308, 0.79, 0.092), 0.0118, 0.0095),
    ], 0.016)
    for z, length, tilt in ((0.001, 0.058, -0.008), (0.023, 0.076, -0.003), (0.045, 0.081, 0.002), (0.067, 0.071, 0.007)):
        knuckle, middle = (0.331, 0.798, z), (0.33, 0.798 - length * 0.5, z + tilt * 0.6)
        finger = np.minimum(capsule(p, knuckle, middle, 0.0106, 0.0098),
                            capsule(p, middle, (0.317, 0.798 - length, z + tilt), 0.0098, 0.0084))
        hand = blend([hand, finger], 0.006)
    leg = blend([
        capsule(p, HIP, KNEE, 0.08, 0.047),
        capsule(p, KNEE, ANKLE, 0.047, 0.029),
        capsule(p, (0.105, 0.8, 0.032), (0.108, 0.62, 0.034), 0.058, 0.04),
        capsule(p, (0.09, 0.79, -0.034), (0.1, 0.6, -0.026), 0.058, 0.04),
        ellipsoid(p, (0.076, 0.57, 0.034), (0.025, 0.045, 0.026)),
        ellipsoid(p, (0.134, 0.6, 0.03), (0.022, 0.055, 0.026)),
        ellipsoid(p, (0.102, 0.503, 0.042), (0.032, 0.036, 0.022)),
        ellipsoid(p, (0.085, 0.375, -0.034), (0.034, 0.1, 0.038)),
        ellipsoid(p, (0.124, 0.385, -0.03), (0.03, 0.09, 0.036)),
        ellipsoid(p, (0.106, 0.087, -0.022), (0.036, 0.018, 0.022)),
    ], 0.036)
    foot = blend([
        capsule(p, (0.105, 0.036, -0.052), (0.115, 0.03, 0.05), 0.032, 0.031),
        capsule(p, (0.106, 0.13, -0.036), (0.106, 0.045, -0.055), 0.022, 0.03),
        capsule(p, (0.106, 0.085, -0.012), (0.116, 0.036, 0.085), 0.033, 0.026),
        ellipsoid(p, (0.121, 0.022, 0.098), (0.045, 0.024, 0.05)),
    ], 0.026)
    for x, z, r in ((0.092, 0.148, 0.0145), (0.112, 0.151, 0.0112), (0.129, 0.146, 0.0105), (0.144, 0.138, 0.01), (0.157, 0.126, 0.0095)):
        foot = blend([foot, capsule(p, (x, 0.02, 0.105), (x, 0.013, z), r)], 0.007)
    if apart:
        return np.minimum(torso, leg), np.minimum(arm, hand)
    trunk = blend([torso, neck], 0.03)
    trunk = blend([trunk, head], 0.018)
    trunk = blend([trunk, arm], 0.02)
    trunk = blend([trunk, leg], 0.026)
    trunk = blend([trunk, hand], 0.014)
    trunk = blend([trunk, foot], 0.022)
    return np.maximum(trunk, -points[..., 1])  # Flat soles.


# Seeds for the parts: a name, then capsules (a, b, reach). Bigger reach takes
# more of the space between two seeds. Names of paired parts get a side.
MIDDLE = {
    "Head": [((0, 1.70, 0), (0, 1.64, 0.03), 0.09)],
    "Neck": [((0, 1.545, -0.02), (0, 1.57, -0.03), 0.06)],
    "Chest": [((-0.1, 1.36, 0.09), (0.1, 1.36, 0.09), 0.06)],
    "Belly": [((-0.05, 1.18, 0.09), (0.05, 1.18, 0.09), 0.05), ((-0.05, 1.06, 0.09), (0.05, 1.06, 0.09), 0.05)],
    "Upper back": [((-0.09, 1.36, -0.1), (0.09, 1.36, -0.1), 0.06), ((-0.09, 1.27, -0.09), (0.09, 1.27, -0.09), 0.05)],
    "Lower back": [((-0.07, 1.1, -0.09), (0.07, 1.1, -0.09), 0.058)],
}
SIDES = {
    "shoulder": [((0.195, 1.43, 0), (0.2, 1.415, 0), 0.062)],
    "upper arm": [((0.215, 1.325, 0), (0.24, 1.23, 0), 0.04)],
    "elbow": [((0.262, 1.15, -0.022), (0.264, 1.14, -0.02), 0.036)],
    "forearm": [((0.278, 1.08, -0.01), (0.3, 0.985, 0.01), 0.03)],
    "wrist": [((0.316, 0.915, 0.02), (0.32, 0.9, 0.024), 0.022)],
    "hand": [((0.33, 0.83, 0.035), (0.33, 0.74, 0.035), 0.03)],
    "hip": [((0.09, 0.945, 0.07), (0.15, 0.95, 0.03), 0.055)],
    "glute": [((0.075, 0.925, -0.1), (0.1, 0.925, -0.1), 0.06)],
    "thigh": [((0.105, 0.8, 0.07), (0.105, 0.62, 0.06), 0.05)],
    "hamstring": [((0.092, 0.79, -0.07), (0.1, 0.62, -0.05), 0.05)],
    "knee": [((0.102, 0.51, 0.03), (0.102, 0.495, 0.03), 0.045), ((0.102, 0.51, -0.03), (0.102, 0.495, -0.03), 0.045)],
    "shin": [((0.103, 0.4, 0.03), (0.106, 0.18, 0.01), 0.022)],
    "calf": [((0.103, 0.4, -0.06), (0.106, 0.18, -0.045), 0.03)],
    "ankle": [((0.106, 0.098, -0.02), (0.106, 0.092, -0.015), 0.034)],
    "foot": [((0.108, 0.02, -0.05), (0.12, 0.02, 0.12), 0.034)],
}


def seeds():
    for name, shapes in MIDDLE.items():
        yield name, shapes
    for side, sign in (("Right", -1), ("Left", 1)):
        for name, shapes in SIDES.items():
            flip = np.array([sign, 1, 1])
            yield f"{side} {name}", [(np.array(a) * flip, np.array(b) * flip, r) for a, b, r in shapes]


NAMES = [name for name, _ in seeds()]


ARMS = np.array([name.endswith(("upper arm", "elbow", "forearm", "wrist", "hand")) for name in NAMES])


def reach(p):
    """How far each part is. Skin of the trunk is never the arm's beside it."""
    fields = np.stack([np.min([capsule(p, a, b, r) for a, b, r in shapes], axis=0) for _, shapes in seeds()])
    trunk, arm = distance(p, apart=True)
    beside = np.clip(arm - trunk, 0, 0.05)
    fields[ARMS] += 4 * beside
    return fields


def gap(fields):
    order = np.partition(fields, 1, axis=0)
    return order[1] - order[0]


def surface(p):
    """Distance to the skin with the grooves cut."""
    return distance(p) + 0.0026 * np.exp(-((gap(reach(p)) / 0.007) ** 2))


def slope(p, e=0.0012):
    """The direction out of the body."""
    out = np.stack([surface(p + e * axis) - surface(p - e * axis) for axis in np.eye(3)], axis=-1)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)


def split(vertices, faces):
    """Cut every triangle that crosses a border. Returns the part of each."""
    fields = reach(vertices)
    owner = fields.argmin(axis=0)
    points, made = list(vertices), {}

    def border(i, j):
        key = (min(i, j), max(i, j))
        if key not in made:
            a, b = owner[key[0]], owner[key[1]]
            here, there = fields[b, key[0]] - fields[a, key[0]], fields[a, key[1]] - fields[b, key[1]]
            t = np.clip(here / max(here + there, 1e-9), 0.05, 0.95)
            made[key] = len(points)
            points.append(vertices[key[0]] * (1 - t) + vertices[key[1]] * t)
        return made[key]

    mixed = (owner[faces] != owner[faces[:, :1]]).any(axis=1)
    out, part = list(faces[~mixed]), list(owner[faces[~mixed, 0]])
    for face in faces[mixed]:
        kinds = len(set(owner[face]))
        if kinds == 3:
            points.append(vertices[face].mean(axis=0))
            middle = len(points) - 1
            for n in range(3):
                i, j, k = np.roll(face, -n)
                out += [(i, border(i, j), middle), (i, middle, border(k, i))]
                part += [owner[i]] * 2
        else:
            n = next(n for n in range(3) if owner[face[(n + 1) % 3]] == owner[face[(n + 2) % 3]])
            i, j, k = np.roll(face, -n)
            ij, ki = border(i, j), border(k, i)
            out += [(i, ij, ki), (ij, j, k), (ij, k, ki)]
            part += [owner[i], owner[j], owner[j]]
    return np.array(points), np.array(out), np.array(part)


def sculpt():
    half = np.arange(0, 0.4, STEP)
    axes = [half, np.arange(-0.03, 1.84, STEP), np.arange(-0.2, 0.22, STEP)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), axis=-1)
    field = distance(grid)
    skin = np.abs(field) < 0.02
    field[skin] = surface(grid[skin])
    field = np.concatenate([field[:0:-1], field])  # Both halves are the same.
    vertices, faces, _, _ = measure.marching_cubes(field, 0, spacing=(STEP,) * 3)
    vertices += [-half[-1], axes[1][0], axes[2][0]]
    vertices, faces = fast_simplification.simplify(
        vertices.astype("f4"), faces.astype("i4"), target_count=TRIANGLES, agg=3)
    vertices, faces, part = split(vertices.astype(float), faces)
    for _ in range(2):  # Back onto the skin.
        vertices -= slope(vertices) * np.clip(surface(vertices), -0.003, 0.003)[:, None]
    normals = slope(vertices)
    a, b, c = (vertices[faces[:, n]] for n in range(3))
    if np.einsum("ij,ij->i", np.cross(b - a, c - a), normals[faces[:, 0]]).sum() < 0:
        faces = faces[:, ::-1]
    seam = 1 - 0.6 * np.exp(-((gap(reach(vertices)) / 0.007) ** 2))
    # Darken creases: how deep inside the body is a point just off the skin?
    open_air = np.clip(distance(vertices + normals * 0.03) / 0.03, 0, 1)
    return vertices, normals, seam * (0.55 + 0.45 * open_air), faces, part


def write(path):
    vertices, normals, shade, faces, part = sculpt()
    assert len(vertices) < 65536
    out = [b"BODY", struct.pack("<II", len(vertices), len(NAMES))]
    row = np.zeros(len(vertices), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("s", "u1")])
    row["p"] = np.round(vertices * 10000)
    row["n"] = np.round(normals * 127)
    row["s"] = np.round(shade * 255)
    out.append(row.tobytes())
    for index, name in enumerate(NAMES):
        mine = faces[part == index].astype("<u2").ravel()
        assert len(mine), f"{name} has no skin"
        out += [struct.pack("<B", len(name)), name.encode(), struct.pack("<I", len(mine)), mine.tobytes()]
        print(f"{name:16} {len(mine) // 3:6} triangles")
    data = b"".join(out)
    open(path, "wb").write(data)
    print(len(vertices), "vertices,", len(faces), "triangles,", len(data) // 1024, "KB")


if __name__ == "__main__":
    write(sys.argv[1])

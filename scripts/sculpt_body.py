"""Sculpt the 3D body that marks aches, and write it for the app.

    pip install numpy scikit-image
    python3 scripts/sculpt_body.py ios/LifeRPG/Resources/body.mesh

The body is a blend of ellipsoids and tapered capsules, 1.8 m tall. It faces
+z, and its own left side is +x. Every point belongs to the body part whose
seed is nearest, and a shallow groove is cut where two parts meet.

File, little endian: "BODY", then counts of vertices and parts (UInt32 each).
Vertices are x, y, z (Int16, tenths of a millimetre), a normal (3 Int8) and a
shade (UInt8). Each part is a name length (UInt8), its UTF-8 name, a count of
indices (UInt32) and the indices (UInt32 each).
"""

import struct
import sys

import numpy as np
from skimage import measure

STEP = 0.0062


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


def distance(points):
    """Distance to the skin. The body is symmetrical, so one half is enough."""
    p = points.copy()
    p[..., 0] = np.abs(p[..., 0])
    head = blend([
        ellipsoid(p, (0, 1.705, -0.012), (0.074, 0.096, 0.092)),
        ellipsoid(p, (0, 1.645, 0.026), (0.053, 0.062, 0.062)),
        ellipsoid(p, (0.02, 1.603, 0.052), (0.026, 0.02, 0.026)),
        ellipsoid(p, (0.042, 1.662, 0.045), (0.024, 0.022, 0.028)),
        capsule(p, (0, 1.709, 0.075), (0.03, 1.711, 0.066), 0.012),
    ], 0.03)
    head = carve(head, ellipsoid(p, (0.031, 1.688, 0.092), (0.02, 0.012, 0.018)), 0.014)
    head = blend([head, capsule(p, (0, 1.695, 0.082), (0, 1.659, 0.096), 0.006, 0.0115)], 0.014)
    head = blend([head, capsule(p, (0, 1.632, 0.078), (0.014, 1.631, 0.074), 0.008, 0.006)], 0.012)
    head = blend([head, ellipsoid(p, (0.077, 1.676, -0.012), (0.01, 0.029, 0.018))], 0.01)
    neck = blend([
        capsule(p, (0, 1.49, -0.022), (0, 1.63, -0.012), 0.06, 0.054),
        capsule(p, (0.018, 1.478, 0.036), (0.052, 1.61, -0.012), 0.014, 0.018),
    ], 0.02)
    torso = blend([
        ellipsoid(p, (0, 1.315, -0.008), (0.152, 0.195, 0.102)),
        ellipsoid(p, (0, 1.1, 0.0), (0.126, 0.15, 0.086)),
        ellipsoid(p, (0, 0.965, -0.004), (0.156, 0.098, 0.096)),
        capsule(p, (0.02, 1.565, -0.035), (0.16, 1.468, -0.028), 0.036, 0.034),
        ellipsoid(p, (0.108, 1.27, -0.045), (0.062, 0.145, 0.056)),
    ], 0.05)
    torso = blend([
        torso,
        ellipsoid(p, (0.074, 1.365, 0.066), (0.082, 0.058, 0.04)),
        ellipsoid(p, (0.088, 1.395, -0.082), (0.066, 0.082, 0.032)),
        capsule(p, (0.034, 1.3, -0.092), (0.036, 1.03, -0.07), 0.024, 0.024),
        capsule(p, (0.02, 1.462, 0.052), (0.165, 1.482, 0.012), 0.011, 0.011),
        ellipsoid(p, (0.072, 0.922, -0.062), (0.082, 0.086, 0.07)),
    ], 0.022)
    muscles = [ellipsoid(p, (0.034, y, 0.082), (0.031, 0.031, 0.016)) for y in (1.225, 1.16, 1.095)]
    muscles.append(ellipsoid(p, (0.032, 1.01, 0.078), (0.032, 0.055, 0.016)))
    muscles.append(ellipsoid(p, (0.108, 1.09, 0.03), (0.03, 0.085, 0.055)))
    torso = blend([torso] + muscles, 0.016)
    arm = blend([
        capsule(p, SHOULDER, ELBOW, 0.05, 0.037),
        capsule(p, ELBOW, WRIST, 0.039, 0.025),
        ellipsoid(p, (0.196, 1.43, -0.01), (0.06, 0.078, 0.062)),
        capsule(p, (0.216, 1.335, 0.014), (0.243, 1.225, 0.008), 0.036, 0.031),
        capsule(p, (0.218, 1.345, -0.036), (0.247, 1.235, -0.04), 0.034, 0.026),
        capsule(p, (0.276, 1.115, -0.01), (0.29, 1.02, 0.0), 0.037, 0.034),
        ellipsoid(p, (0.262, 1.14, -0.05), (0.02, 0.024, 0.016)),
    ], 0.022)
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
        capsule(p, HIP, KNEE, 0.086, 0.047),
        capsule(p, KNEE, ANKLE, 0.047, 0.029),
        capsule(p, (0.105, 0.8, 0.032), (0.108, 0.62, 0.034), 0.058, 0.04),
        capsule(p, (0.09, 0.79, -0.034), (0.1, 0.6, -0.026), 0.058, 0.04),
        ellipsoid(p, (0.076, 0.57, 0.034), (0.025, 0.045, 0.026)),
        ellipsoid(p, (0.134, 0.6, 0.03), (0.022, 0.055, 0.026)),
        ellipsoid(p, (0.102, 0.503, 0.042), (0.032, 0.036, 0.022)),
        ellipsoid(p, (0.085, 0.375, -0.034), (0.034, 0.1, 0.038)),
        ellipsoid(p, (0.124, 0.385, -0.03), (0.03, 0.09, 0.036)),
        ellipsoid(p, (0.106, 0.087, -0.022), (0.036, 0.018, 0.022)),
    ], 0.024)
    foot = blend([
        capsule(p, (0.105, 0.036, -0.052), (0.115, 0.03, 0.05), 0.034, 0.031),
        capsule(p, (0.106, 0.085, -0.012), (0.116, 0.036, 0.085), 0.033, 0.026),
        ellipsoid(p, (0.121, 0.022, 0.098), (0.045, 0.024, 0.05)),
    ], 0.026)
    for x, z, r in ((0.092, 0.148, 0.0145), (0.112, 0.151, 0.0112), (0.129, 0.146, 0.0105), (0.144, 0.138, 0.01), (0.157, 0.126, 0.0095)):
        foot = blend([foot, capsule(p, (x, 0.02, 0.105), (x, 0.013, z), r)], 0.007)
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
    "Neck": [((0, 1.545, -0.02), (0, 1.56, -0.02), 0.05)],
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


def nearest(p):
    """The nearest part, and how much farther the second nearest is."""
    fields = np.stack([np.min([capsule(p, a, b, r) for a, b, r in shapes], axis=0) for _, shapes in seeds()])
    order = np.partition(fields, 1, axis=0)
    return fields.argmin(axis=0), order[1] - order[0]


def sculpt():
    axes = [np.arange(-0.4, 0.4 + STEP, STEP), np.arange(-0.03, 1.84, STEP), np.arange(-0.2, 0.22, STEP)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), axis=-1)
    field = distance(grid)
    skin = np.abs(field) < 0.03
    _, gap = nearest(grid[skin])
    field[skin] += 0.0032 * np.exp(-((gap / 0.007) ** 2))
    vertices, faces, _, _ = measure.marching_cubes(field, 0, spacing=(STEP,) * 3)
    vertices += [axis[0] for axis in axes]

    # Relax the grid pattern a little, then take normals from the triangles.
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    for amount in (0.5, -0.52, 0.5, -0.52):
        total = np.zeros_like(vertices); count = np.zeros(len(vertices))
        np.add.at(total, edges[:, 0], vertices[edges[:, 1]]); np.add.at(count, edges[:, 0], 1)
        vertices = vertices + amount * (total / count[:, None] - vertices)
    flat = np.cross(vertices[faces[:, 1]] - vertices[faces[:, 0]], vertices[faces[:, 2]] - vertices[faces[:, 0]])
    if (np.einsum("ij,ij->i", vertices[faces[:, 0]], flat)).sum() < 0:  # Outward triangles.
        faces = faces[:, ::-1]; flat = -flat
    normals = np.zeros_like(vertices)
    for corner in range(3):
        np.add.at(normals, faces[:, corner], flat)
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)

    _, gap = nearest(vertices)
    seam = 1 - 0.72 * np.exp(-((gap / 0.0085) ** 2))
    # Darken creases: how deep inside the body is a point just off the skin?
    open_air = np.clip(distance(vertices + normals * 0.03) / 0.03, 0, 1)
    shade = seam * (0.55 + 0.45 * open_air)
    part, _ = nearest(vertices[faces].mean(axis=1))
    return vertices, normals, shade, faces, part


def write(path):
    vertices, normals, shade, faces, part = sculpt()
    out = [b"BODY", struct.pack("<II", len(vertices), len(NAMES))]
    row = np.zeros(len(vertices), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("s", "u1")])
    row["p"] = np.round(vertices * 10000)
    row["n"] = np.round(normals * 127)
    row["s"] = np.round(shade * 255)
    out.append(row.tobytes())
    for index, name in enumerate(NAMES):
        mine = faces[part == index].astype("<u4").ravel()
        assert len(mine), f"{name} has no skin"
        out += [struct.pack("<B", len(name)), name.encode(), struct.pack("<I", len(mine)), mine.tobytes()]
        print(f"{name:16} {len(mine) // 3:6} triangles")
    data = b"".join(out)
    open(path, "wb").write(data)
    print(len(vertices), "vertices,", len(faces), "triangles,", len(data) // 1024, "KB")


if __name__ == "__main__":
    write(sys.argv[1])

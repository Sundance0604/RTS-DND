"""Fit the BG3 longbow to the target hand.

The target 82-bone hand closes around a grip of roughly 2.5 cm radius, while
WPN_HUM_Longbow_A_1 is modelled at BG3 proportions: the actual waist at z~0
is 3.8 cm wide (local X) x 7.8 cm deep (local Y).  Narrow the bow's
cross-section to sx=0.60, sy=0.40 while keeping its 1.946 m length, and
re-derive normals/tangents for the non-uniform scale.  The static string was
already removed by make_bow_body.py.
"""
import struct
from pathlib import Path

import numpy as np

SRC = (Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1_body.meshbin")
DST = (Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1_fitted.meshbin")
SX, SY = 0.60, 0.40

raw = SRC.read_bytes()
pos = 0


def read_i32():
    global pos
    value = struct.unpack_from("<i", raw, pos)[0]
    pos += 4
    return value


mesh_count = read_i32()
out = bytearray(struct.pack("<i", mesh_count))
for _ in range(mesh_count):
    n = read_i32()
    positions = np.frombuffer(raw, dtype="<f4", count=n * 3, offset=pos).reshape(n, 3).copy()
    pos += n * 12
    normals = np.frombuffer(raw, dtype="<f4", count=n * 3, offset=pos).reshape(n, 3).copy()
    pos += n * 12
    uvs = np.frombuffer(raw, dtype="<f4", count=n * 2, offset=pos).reshape(n, 2).copy()
    pos += n * 8
    tangents = np.frombuffer(raw, dtype="<f4", count=n * 4, offset=pos).reshape(n, 4).copy()
    pos += n * 16
    index_count = read_i32()
    indices = np.frombuffer(raw, dtype="<i4", count=index_count, offset=pos).copy()
    pos += index_count * 4

    scale = np.array([SX, SY, 1.0], dtype=np.float32)
    inv_scale = 1.0 / scale
    new_positions = positions * scale
    new_normals = normals * inv_scale
    new_normals /= np.linalg.norm(new_normals, axis=1, keepdims=True)
    new_tangents = np.empty_like(tangents)
    xyz = tangents[:, :3] * inv_scale
    xyz /= np.linalg.norm(xyz, axis=1, keepdims=True)
    # Gram-Schmidt against the transformed normal.
    xyz -= new_normals * np.sum(xyz * new_normals, axis=1, keepdims=True)
    xyz /= np.linalg.norm(xyz, axis=1, keepdims=True)
    new_tangents[:, :3] = xyz
    new_tangents[:, 3] = tangents[:, 3]

    out.extend(struct.pack("<i", n))
    out.extend(new_positions.astype("<f4").tobytes())
    out.extend(new_normals.astype("<f4").tobytes())
    out.extend(uvs.astype("<f4").tobytes())
    out.extend(new_tangents.astype("<f4").tobytes())
    out.extend(struct.pack("<i", index_count))
    out.extend(indices.astype("<i4").tobytes())
    print(f"surface: {n} vertices, {index_count} indices")
    print(f"bbox X {new_positions[:,0].min():+.4f}..{new_positions[:,0].max():+.4f}  "
          f"Y {new_positions[:,1].min():+.4f}..{new_positions[:,1].max():+.4f}  "
          f"Z {new_positions[:,2].min():+.4f}..{new_positions[:,2].max():+.4f}")
    print(f"grip waist centre (mesh): X {(-0.0425)*SX:+.4f}  Y {0.027*SY:+.4f}")
    print(f"string tips (mesh): X {0.1985*SX:+.4f}  Y {0.0275*SY:+.4f}  Z +-0.867")

DST.write_bytes(out)
print("wrote", DST, len(out))

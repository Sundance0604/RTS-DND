import struct
from collections import deque
from pathlib import Path

import numpy as np

src = (Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin")
dst = (Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1_body.meshbin")
raw = src.read_bytes()
pos = 0


def read_i32():
    global pos
    value = struct.unpack_from("<i", raw, pos)[0]
    pos += 4
    return value


mesh_count = read_i32()
assert mesh_count == 1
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
    indices = np.frombuffer(raw, dtype="<i4", count=index_count, offset=pos).reshape(-1, 3).copy()
    pos += index_count * 4

    adjacency = [[] for _ in range(n)]
    for a, b, c in indices:
        for u, v in ((a, b), (b, c), (c, a)):
            adjacency[u].append(v)
            adjacency[v].append(u)

    seen = np.zeros(n, dtype=bool)
    remove = np.zeros(n, dtype=bool)

    def mark(members):
        for m in members:
            remove[m] = True

    removed_components = 0
    for start in range(n):
        if seen[start]:
            continue
        queue = deque([start])
        seen[start] = True
        members = []
        while queue:
            v = queue.popleft()
            members.append(v)
            for w in adjacency[v]:
                if not seen[w]:
                    seen[w] = True
                    queue.append(w)
        pts = positions[members]
        mn = pts.min(axis=0)
        mx = pts.max(axis=0)
        # The six thin strips on each half of the bow are the baked bowstring.
        # They sit at x~0.195..0.200, y~0.025..0.030, z=-0.867..0.867.
        is_string = (
            mn[0] > 0.19 and mx[0] < 0.205
            and mn[1] > 0.02 and mx[1] < 0.035
            and (mx[2] - mn[2]) > 0.7
        )
        # The two small metal stops are part of the static string. Leaving
        # them on the rigid bow makes them float below the wrist at full draw.
        is_stop = (
            mn[0] > 0.19 and mx[0] < 0.205
            and mn[1] > 0.019 and mx[1] < 0.036
            and mn[2] > -0.158 and mx[2] < -0.108
        )
        if is_string or is_stop:
            mark(members)
            removed_components += 1

    keep = ~remove
    old_to_new = np.full(n, -1, dtype=np.int32)
    old_to_new[keep] = np.arange(int(keep.sum()), dtype=np.int32)
    out.extend(struct.pack("<i", int(keep.sum())))
    out.extend(positions[keep].astype("<f4").tobytes())
    out.extend(normals[keep].astype("<f4").tobytes())
    out.extend(uvs[keep].astype("<f4").tobytes())
    out.extend(tangents[keep].astype("<f4").tobytes())
    keep_triangles = keep[indices].all(axis=1)
    new_indices = old_to_new[indices[keep_triangles]]
    out.extend(struct.pack("<i", int(new_indices.size)))
    out.extend(new_indices.astype("<i4").tobytes())
    print("removed string components:", removed_components)
    print("vertices:", n, "->", int(keep.sum()), "triangles:", len(indices), "->", len(new_indices))

dst.write_bytes(out)
print(dst)

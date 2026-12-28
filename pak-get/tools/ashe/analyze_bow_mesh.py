import struct
from collections import defaultdict, deque
from pathlib import Path

import numpy as np

path = (Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin")
raw = path.read_bytes()
pos = 0


def read_i32():
    global pos
    value = struct.unpack_from("<i", raw, pos)[0]
    pos += 4
    return value


meshes = read_i32()
print("meshes", meshes)
for mi in range(meshes):
    n = read_i32()
    positions = np.frombuffer(raw, dtype="<f4", count=n * 3, offset=pos).reshape(n, 3).copy()
    pos += n * 12
    normal_pos = pos
    pos += n * 12
    uv_pos = pos
    pos += n * 8
    tangent_pos = pos
    pos += n * 16
    index_count = read_i32()
    indices = np.frombuffer(raw, dtype="<i4", count=index_count, offset=pos).reshape(-1, 3).copy()
    pos += index_count * 4
    print("mesh", mi, "vertices", n, "triangles", len(indices))

    adjacency = [[] for _ in range(n)]
    for a, b, c in indices:
        adjacency[a].append(b); adjacency[a].append(c)
        adjacency[b].append(a); adjacency[b].append(c)
        adjacency[c].append(a); adjacency[c].append(b)

    seen = np.zeros(n, dtype=bool)
    components = []
    for start in range(n):
        if seen[start]:
            continue
        q = deque([start])
        seen[start] = True
        members = []
        while q:
            v = q.popleft()
            members.append(v)
            for w in adjacency[v]:
                if not seen[w]:
                    seen[w] = True
                    q.append(w)
        components.append(members)

    components.sort(key=len, reverse=True)
    print("components", len(components))
    for ci, members in enumerate(components[:20]):
        pts = positions[members]
        mn, mx = pts.min(axis=0), pts.max(axis=0)
        print(
            f"  comp {ci}: verts={len(members)} "
            f"min=({mn[0]:.3f},{mn[1]:.3f},{mn[2]:.3f}) "
            f"max=({mx[0]:.3f},{mx[1]:.3f},{mx[2]:.3f}) "
            f"size=({mx[0]-mn[0]:.3f},{mx[1]-mn[1]:.3f},{mx[2]-mn[2]:.3f})"
        )

    # Coarse spatial histogram along X/Z to show the bow silhouette.
    print("X bins (min,max,count):")
    for lo in np.linspace(positions[:, 0].min(), positions[:, 0].max(), 9)[:-1]:
        hi = lo + (positions[:, 0].max() - positions[:, 0].min()) / 8
        sel = positions[(positions[:, 0] >= lo) & (positions[:, 0] <= hi)]
        print(f"  {lo:.3f}..{hi:.3f} n={len(sel)} z={sel[:,2].min():.3f}..{sel[:,2].max():.3f}")

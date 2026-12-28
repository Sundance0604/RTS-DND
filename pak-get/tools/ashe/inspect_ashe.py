import json
import struct
import sys

import numpy as np

path = sys.argv[1]
with open(path, "rb") as f:
    f.read(12)
    n, t = struct.unpack("<I4s", f.read(8))
    j = json.loads(f.read(n).decode("utf-8"))

nodes = j["nodes"]
names = [x.get("name", "") for x in nodes]
parent = {}
for i, x in enumerate(nodes):
    for c in x.get("children", []):
        parent[c] = i


def local(i):
    x = nodes[i]
    if "matrix" in x:
        return np.array(x["matrix"], dtype=float).reshape(4, 4, order="F")
    T = np.eye(4)
    T[:3, 3] = x.get("translation", [0, 0, 0])
    x_, y_, z_, w_ = x.get("rotation", [0, 0, 0, 1])
    R = np.array(
        [
            [1 - 2 * (y_ * y_ + z_ * z_), 2 * (x_ * y_ - z_ * w_), 2 * (x_ * z_ + y_ * w_)],
            [2 * (x_ * y_ + z_ * w_), 1 - 2 * (x_ * x_ + z_ * z_), 2 * (y_ * z_ - x_ * w_)],
            [2 * (x_ * z_ - y_ * w_), 2 * (y_ * z_ + x_ * w_), 1 - 2 * (x_ * x_ + y_ * y_)],
        ]
    )
    S = np.diag(list(x.get("scale", [1, 1, 1])) + [1])
    M = np.eye(4)
    M[:3, :3] = R @ S[:3, :3]
    M[:3, 3] = x.get("translation", [0, 0, 0])
    return M


def world(i):
    M = local(i)
    while i in parent:
        i = parent[i]
        M = local(i) @ M
    return M


selected = [
    "root", "hip", "spine", "Chest", "Neck", "head",
    "L_Shoulder", "L_upArm", "L_foreArm", "L_hand", "R_Shoulder", "R_upArm", "R_foreArm", "R_hand",
    "L_thigh", "L_knee", "L_foot", "L_toe", "R_thigh", "R_knee", "R_foot", "R_toe",
    "Bow_01", "Bow_02", "Bow_05", "Bow_Pull", "Main_Arrow", "Arrow_1", "Arrow_2", "Arrow_3", "Quiverful2",
]
for name in selected:
    if name not in names:
        print("MISSING", name)
        continue
    i = names.index(name)
    p = parent.get(i)
    W = world(i)
    print(
        f"{name:14s} parent={names[p] if p is not None else '-':14s} "
        f"localT={nodes[i].get('translation')} world=({W[0,3]:.4f},{W[1,3]:.4f},{W[2,3]:.4f})"
    )

for name in ["root", "hip", "spine", "Chest", "Neck", "head", "L_hand", "R_hand", "L_foreArm", "R_foreArm"]:
    if name in names:
        i = names.index(name)
        print("CHILDREN", name, [names[c] for c in nodes[i].get("children", [])])

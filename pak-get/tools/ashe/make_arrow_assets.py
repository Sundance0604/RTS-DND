"""Prepare the BG3 normal arrow (WPN_ARR_Arrow_Normal_A) as one LOD0 surface.

The GR2->meshbin conversion (tools/bg3pak Bg3Pak.dll meshbin) writes all five
LODs. The preview only needs the highest-detail mesh; write it as a
single-surface meshbin. Also emit a tiny uniform DDS mask for the project's
mask-only equipment shader (metal colour for the arrow).
"""
import struct
from pathlib import Path

SRC = (Path(__file__).resolve().parents[3] / "pak-get/tools/arrow_work/WPN_ARR_Arrow_Normal_A.meshbin")
DST_MESH = (Path(__file__).resolve().parents[3] / "pak-get/tools/arrow_work/arrow_normal_a.meshbin")
DST_MASK = (Path(__file__).resolve().parents[3] / "pak-get/tools/arrow_work/arrow_metal_mask.dds")

raw = SRC.read_bytes()
pos = 0


def read_i32():
    global pos
    v = struct.unpack_from("<i", raw, pos)[0]
    pos += 4
    return v


count = read_i32()
best = None
for _ in range(count):
    start = pos
    n = read_i32()
    pos += n * 12 + n * 12 + n * 8 + n * 16
    idx = read_i32()
    pos += idx * 4
    chunk = raw[start:pos]
    if best is None or n > best[0]:
        best = (n, idx, chunk)
print("meshes", count, "picked vertices", best[0], "indices", best[1])
DST_MESH.write_bytes(struct.pack("<i", 1) + best[2])
print("wrote", DST_MESH, DST_MESH.stat().st_size)

# Uniform DDS mask: R=178,G=158,B=122 -> shader mixes steel/accent to a warm metal.
# 1024x1024 because the equipment importer requires every mask to be at least 1024 px.
W = H = 1024
R, G, B, A = 178, 158, 122, 255
header = bytearray()
header += b"DDS "
header += struct.pack("<I", 124)              # header size
header += struct.pack("<I", 0x100F)           # caps | height | width | pitch | pixelformat
header += struct.pack("<I", H)
header += struct.pack("<I", W)
header += struct.pack("<I", W * 4)            # pitch
header += struct.pack("<I", 0)                # depth
header += struct.pack("<I", 1)                # mipmaps
header += b"\x00" * 44                        # reserved[11]
header += struct.pack("<I", 32)               # pixel format size
header += struct.pack("<I", 0x41)             # RGB | ALPHAPIXELS
header += struct.pack("<I", 0)                # fourcc (uncompressed)
header += struct.pack("<I", 32)               # bits per pixel
header += struct.pack("<I", 0x00FF0000)       # R
header += struct.pack("<I", 0x0000FF00)       # G
header += struct.pack("<I", 0x000000FF)       # B
header += struct.pack("<I", 0xFF000000)       # A
header += struct.pack("<I", 0x1000)           # caps: texture
header += struct.pack("<I", 0)                # caps2
header += struct.pack("<I", 0)                # caps3
header += struct.pack("<I", 0)                # caps4
header += struct.pack("<I", 0)                # reserved2
assert len(header) == 128, len(header)
pixel = bytes([B, G, R, A])
DST_MASK.write_bytes(bytes(header) + pixel * (W * H))
print("wrote", DST_MASK, DST_MASK.stat().st_size)

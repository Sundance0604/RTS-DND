import csv
import os
from collections import Counter, defaultdict
from pathlib import Path

WORK = Path(__file__).resolve().parents[1]
MAN = WORK / "manifests"
OUT = WORK / "extracted"


def read_csv(path):
    with open(path, "r", encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def write_csv(path, rows, fields):
    with open(path, "w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


report = read_csv(MAN / "extraction-report.csv")
index_rows = []
by_category = defaultdict(lambda: {"files": 0, "bytes": 0})
by_extension = defaultdict(Counter)
by_extension_bytes = defaultdict(int)

for row in report:
    if row["status"] not in ("extracted", "exists"):
        continue
    added = row["status"] == "extracted"
    rel = f"extracted/{row['category']}/{row['path']}"
    dest = WORK / rel
    if not dest.exists():
        continue
    size = dest.stat().st_size
    by_category[row["category"]]["files"] += 1
    by_category[row["category"]]["bytes"] += size
    ext = os.path.splitext(row["path"])[1].lower() or "<none>"
    by_extension[row["category"]][ext] += 1
    by_extension_bytes[(row["category"], ext)] += size
    index_rows.append(
        {
            "category": row["category"],
            "source_pak": row["pak"],
            "source_path": row["path"],
            "extracted_path": rel.replace("\\", "/"),
            "size_bytes": size,
        }
    )

# Keep the index deterministic and useful for lookups.
index_rows.sort(key=lambda r: (r["category"], r["source_path"].lower()))
write_csv(
    MAN / "extracted-files.csv",
    index_rows,
    ["category", "source_pak", "source_path", "extracted_path", "size_bytes"],
)

summary = []
for category in sorted(by_category):
    stats = by_category[category]
    exts = ", ".join(
        f"{ext}:{count}"
        for ext, count in sorted(by_extension[category].items(), key=lambda kv: (-kv[1], kv[0]))
    )
    summary.append(
        {
            "category": category,
            "files": stats["files"],
            "bytes": stats["bytes"],
            "gib": round(stats["bytes"] / 1024**3, 3),
            "extensions": exts,
        }
    )
write_csv(MAN / "summary-by-category.csv", summary, ["category", "files", "bytes", "gib", "extensions"])

print(f"indexed files: {len(index_rows)}")
for row in summary:
    print(f"{row['category']:24s} {row['files']:7d} files  {row['gib']:.3f} GiB  {row['extensions']}")

# Armor extension composition specifically.
armor = [r for r in report if r["category"] == "armor" and r["status"] in ("extracted", "exists")]
counts = Counter(os.path.splitext(r["path"])[1].lower() for r in armor)
sizes = Counter()
for r in armor:
    dest = WORK / "extracted" / r["category"] / r["path"]
    sizes[os.path.splitext(r["path"])[1].lower()] += dest.stat().st_size
print("armor extensions:", {k: (counts[k], round(sizes[k] / 1024**3, 3)) for k in sorted(counts)})

# Verify that every effect LSFX listed by the audit exists in the extracted mod tree.
lsfx = read_csv(MAN / "effects-lsfx.csv")
missing_lsfx = []
for row in lsfx:
    dest = OUT / "mods" / "VFX_Library_SHV" / row["path"]
    if not dest.exists():
        missing_lsfx.append(row["path"])
print(f"lsfx listed={len(lsfx)} missing_in_mod_tree={len(missing_lsfx)}")

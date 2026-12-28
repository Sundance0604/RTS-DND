import csv
import os
import re
from pathlib import Path

WORK = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("BG3_DATA", r"D:\software\Steam\steamapps\common\Baldurs Gate 3\Data"))
MOD_ROOT = WORK.parent / ".research"
AUDIT = MOD_ROOT / "BG3-audit"
THREE = AUDIT / "three"
OUT = WORK / "manifests"
OUT.mkdir(exist_ok=True)


def read_csv(path):
    with open(path, "r", encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def write_csv(path, rows, fieldnames):
    with open(path, "w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def canonical_pak(pak_name):
    """BG3 splits very large packages into Foo.pak + Foo_1.pak, Foo_2.pak ... parts.

    The numbered files are not standalone packages; LSLib reads their files through
    the base package. Map every numbered part back to the base package.
    """
    match = re.match(r"^(.*)_(\d+)\.pak$", pak_name, re.IGNORECASE)
    if match:
        base = match.group(1) + ".pak"
        if (DATA / base).exists():
            return base
    return pak_name


def add_plan(plan, seen, category, pak, source_path, detail_source, detail_id):
    source_path = (source_path or "").replace("\\", "/").lstrip("/")
    if not source_path:
        return
    key = (category, pak, source_path.lower())
    if key in seen:
        return
    seen.add(key)
    plan.append(
        {
            "category": category,
            "pak": str(pak),
            "path": source_path,
            "detail_source": detail_source,
            "detail_id": detail_id,
        }
    )


plan = []
seen = set()

# --- Armor: 345 already-resolved candidate files -----------------------------
armor_rows = read_csv(WORK / "BG3-74-armor-paths.csv")
armor_manifest = []
for row in armor_rows:
    part_name = row["分卷文件名"]
    pak_name = canonical_pak(part_name)
    source_path = row["包内路径或待查引用"]
    pak = DATA / pak_name
    add_plan(
        plan,
        seen,
        "armor",
        pak,
        source_path,
        "BG3-74-armor-paths.csv",
        row.get("涉及款式", ""),
    )
    armor_manifest.append(
        {
            "category": "armor",
            "pak": str(pak),
            "path": source_path,
            "part": part_name,
            "size_mib_reported": row.get("包内占用MiB", ""),
            "outfits": row.get("涉及款式", ""),
            "meshes": row.get("涉及网格", ""),
        }
    )
write_csv(
    OUT / "armor-plan.csv",
    armor_manifest,
    ["category", "pak", "path", "part", "size_mib_reported", "outfits", "meshes"],
)

# --- Scenes: unique resolved visual files for the external scene templates ---
scene_rows = read_csv(THREE / "scene-check.csv")
scene_manifest = []
scene_no_visual = []
scene_local = []
for row in scene_rows:
    visual_file = row.get("VisualFile", "")
    if not visual_file:
        scene_no_visual.append(row)
        continue
    if row.get("Source") == "Photobooth":
        # Already supplied by the Photobooth mod package, which is extracted in full.
        scene_local.append(row)
        continue
    archive = row.get("VisualArchive", "")
    if not archive:
        continue
    category = "scenes/effects" if archive == "Effects" else "scenes/models"
    pak = DATA / (archive + ".pak")
    add_plan(plan, seen, category, pak, visual_file, "scene-check.csv", row.get("Template", ""))
    scene_manifest.append(
        {
            "category": category,
            "pak": str(pak),
            "path": visual_file,
            "template": row.get("Template", ""),
            "name": row.get("Name", ""),
            "type": row.get("Type", ""),
            "source": row.get("Source", ""),
            "visual": row.get("Visual", ""),
            "visual_archive": archive,
        }
    )
write_csv(
    OUT / "scenes-plan.csv",
    scene_manifest,
    [
        "category",
        "pak",
        "path",
        "template",
        "name",
        "type",
        "source",
        "visual",
        "visual_archive",
    ],
)
write_csv(
    OUT / "scenes-no-visual.csv",
    scene_no_visual,
    ["Template", "Name", "Type", "Source", "Visual", "Depth", "External", "VisualFile", "VisualArchive"],
)
write_csv(
    OUT / "scenes-local-from-photobooth.csv",
    scene_local,
    ["Template", "Name", "Type", "Source", "Visual", "Depth", "External", "VisualFile", "VisualArchive"],
)

# --- Effects: external references resolved to source assets ------------------
effect_rows = read_csv(THREE / "fx-check.csv")
effect_manifest = []
unresolved = []
archive_to_pak = {
    "Materials": "Materials.pak",
    "Models": "Models.pak",
    "SharedSoundBanks": "SharedSoundBanks.pak",
    "Shared": "Shared.pak",
}
for row in effect_rows:
    source = row.get("Source", "")
    archive = row.get("SourceArchive", "")
    if not source:
        unresolved.append(row)
        continue
    pak_name = archive_to_pak.get(archive)
    if not pak_name:
        raise SystemExit(f"unknown effect source archive: {archive!r}")
    if archive == "Shared" or row.get("Type") == "LightTemplate":
        category = "templates"
    else:
        category = "effects"
    pak = DATA / pak_name
    add_plan(plan, seen, category, pak, source, "fx-check.csv", row.get("ID", ""))
    effect_manifest.append(
        {
            "category": category,
            "pak": str(pak),
            "path": source,
            "id": row.get("ID", ""),
            "type": row.get("Type", ""),
            "name": row.get("Name", ""),
            "source_archive": archive,
            "uses": row.get("Uses", ""),
        }
    )
write_csv(
    OUT / "effects-plan.csv",
    effect_manifest,
    [
        "category",
        "pak",
        "path",
        "id",
        "type",
        "name",
        "source_archive",
        "uses",
    ],
)
write_csv(
    OUT / "effects-unresolved.csv",
    unresolved,
    ["ID", "Type", "Name", "Pak", "Source", "SourceArchive", "Uses", "UnresolvedType"],
)

# --- Mod-side VFX files: all 1,241 LSFX listed by effects.csv ----------------
lsfx_rows = read_csv(THREE / "技能特效.csv")
lsfx_manifest = []
for row in lsfx_rows:
    mod_path = row.get("模组路径", "")
    if not mod_path:
        continue
    mod_path = mod_path.replace("\\", "/").lstrip("/")
    lsfx_manifest.append(
        {
            "category": "effects-mod",
            "pak": str(MOD_ROOT / "VFX_Library_SHV.pak"),
            "path": mod_path,
            "file": row.get("文件", ""),
            "seconds": row.get("时长秒", ""),
            "particles": row.get("粒子组件", ""),
            "lights": row.get("灯光", ""),
            "external_refs": row.get("独立外部引用", ""),
            "unresolved": row.get("未定位", ""),
        }
    )
write_csv(
    OUT / "effects-lsfx.csv",
    lsfx_manifest,
    [
        "category",
        "pak",
        "path",
        "file",
        "seconds",
        "particles",
        "lights",
        "external_refs",
        "unresolved",
    ],
)

# --- Base-game root templates needed by scene lights/tiles/terrain ----------
template_manifest = []
for rel in [
    "Public/Shared/RootTemplates/_merged.lsf",
    "Public/SharedDev/RootTemplates/_merged.lsf",
]:
    pak = DATA / "Shared.pak"
    add_plan(plan, seen, "templates", pak, rel, "scene-check/fx-check", "root template")
    template_manifest.append(
        {"category": "templates", "pak": str(pak), "path": rel, "reason": "root template definitions"}
    )
# The scene audit resolved 85 external templates to the Gustav namespace.
gustav_root = DATA / "Gustav.pak"
add_plan(
    plan,
    seen,
    "templates",
    gustav_root,
    "Public/Gustav/RootTemplates/_merged.lsf",
    "scene-check.csv",
    "Gustav root templates",
)
template_manifest.append(
    {
        "category": "templates",
        "pak": str(gustav_root),
        "path": "Public/Gustav/RootTemplates/_merged.lsf",
        "reason": "Gustav root template definitions used by scene-check",
    }
)
write_csv(OUT / "templates-plan.csv", template_manifest, ["category", "pak", "path", "reason"])
# Any effect LightTemplate already added above as templates; make sure templates-plan lists it.
for item in effect_manifest:
    if item["category"] == "templates":
        template_manifest.append(
            {
                "category": "templates",
                "pak": item["pak"],
                "path": item["path"],
                "reason": "effect light template",
            }
        )
# dedupe templates plan
templates_seen = {}
for row in template_manifest:
    templates_seen[(row["pak"], row["path"].lower())] = row
write_csv(OUT / "templates-plan.csv", list(templates_seen.values()), ["category", "pak", "path", "reason"])

# --- Mods: extract both source mod packages in full --------------------------
mod_manifest = []
for mod_name in ["Photobooth", "VFX_Library_SHV"]:
    catalog = WORK / "tools" / "catalog" / f"{mod_name}.txt"
    entries = [line.strip() for line in catalog.read_text(encoding="utf-8-sig").splitlines() if line.strip()]
    pak = MOD_ROOT / f"{mod_name}.pak"
    for entry in entries:
        mod_manifest.append(
            {"category": f"mods/{mod_name}", "pak": str(pak), "path": entry}
        )
write_csv(OUT / "mods-plan.csv", mod_manifest, ["category", "pak", "path"])

# --- Combined extraction plan ------------------------------------------------
write_csv(OUT / "extract-plan.csv", plan, ["category", "pak", "path", "detail_source", "detail_id"])
all_plan = list(plan)
for row in mod_manifest:
    all_plan.append(
        {
            "category": row["category"],
            "pak": row["pak"],
            "path": row["path"],
            "detail_source": "mods-plan.csv",
            "detail_id": row["category"],
        }
    )
write_csv(OUT / "all-plan.csv", all_plan, ["category", "pak", "path", "detail_source", "detail_id"])

print(f"armor rows: {len(armor_manifest)}")
print(f"scene visual rows: {len(scene_manifest)}")
print(f"effect resolved rows: {len(effect_manifest)}, unresolved: {len(unresolved)}")
print(f"lsfx index rows: {len(lsfx_manifest)}")
print(f"template rows: {len(templates_seen)}")
print(f"mod files: {len(mod_manifest)}")
print(f"combined game extraction rows (deduped): {len(plan)}")

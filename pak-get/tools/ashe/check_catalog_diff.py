from pathlib import Path
import json
for p in [str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/equipment/catalog.json"), str(Path(__file__).resolve().parents[3] / "pak-get/backups/ashe-before/.local__motion__equipment__catalog.json"), str(Path(__file__).resolve().parents[3] / "pak-get/godot_warcraft3-copy/.local/motion/equipment/catalog.json")]:
    try:
        d=json.load(open(p,encoding="utf-8-sig"))
        bows=[r for r in d if r.get("slot")=="bow"]
        print(p.split("\\")[-4:], "rows",len(d),"bows",bows)
    except Exception as e:
        print(p,"ERR",e)

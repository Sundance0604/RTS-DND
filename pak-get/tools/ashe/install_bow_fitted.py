import json, shutil
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get")
eq=root/"godot_warcraft3-copy"/".local"/"motion"/"equipment"/"7FAB511B779764B3F0D1D815"
shutil.copyfile(root/"tools"/"bow_work"/"WPN_HUM_Longbow_A_1_fitted.meshbin", eq/"longbow_a_1_fitted.meshbin")
cat=root/"godot_warcraft3-copy"/".local"/"motion"/"equipment"/"catalog.json"
rows=json.loads(cat.read_text(encoding="utf-8-sig"))
for r in rows:
    if r.get("slot")=="bow" and r.get("name")=="BG3_Longbow_A_1":
        r["mesh"]="7FAB511B779764B3F0D1D815/longbow_a_1_fitted.meshbin"
cat.write_text(json.dumps(rows,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
print([r for r in rows if r.get("slot")=="bow"])

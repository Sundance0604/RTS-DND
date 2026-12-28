import json
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get")
cat=root/"godot_warcraft3-copy"/".local"/"motion"/"equipment"/"catalog.json"
rows=json.loads(cat.read_text(encoding="utf-8-sig"))
rows=[r for r in rows if not (r.get("slot")=="arrow" and r.get("name")=="BG3_Arrow_Normal")]
rows.append({"slot":"arrow","name":"BG3_Arrow_Normal","mesh":"7FAB511B779764B3F0D1D815/arrow_normal_a.meshbin","maps":[{"msk":"7FAB511B779764B3F0D1D815/arrow_metal_mask.dds"}]})
cat.write_text(json.dumps(rows,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
print("rows",len(rows),"arrows",[r for r in rows if r.get("slot")=="arrow"])

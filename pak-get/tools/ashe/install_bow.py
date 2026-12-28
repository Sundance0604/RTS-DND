import hashlib, json, shutil
from pathlib import Path
root=(Path(__file__).resolve().parents[3] / "pak-get/godot_warcraft3-copy")
key=hashlib.sha256(b"BG3|WPN_HUM_Longbow_A_1").hexdigest()[:24].upper()
folder=root/".local"/"motion"/"equipment"/key
folder.mkdir(parents=True, exist_ok=True)
shutil.copyfile(str(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin"), folder/"longbow_a_1.meshbin")
shutil.copyfile(str(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1_GMSK.DDS"), folder/"longbow_a_1_msk.dds")
# Keep the original GR2 and grayscale glow map beside the runtime pieces for provenance.
shutil.copyfile(str(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.GR2"), folder/"WPN_HUM_Longbow_A_1.GR2")
shutil.copyfile(str(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1_GM.DDS"), folder/"longbow_a_1_GM.dds")
catalog_path=root/".local"/"motion"/"equipment"/"catalog.json"
rows=json.loads(catalog_path.read_text(encoding="utf-8-sig"))
rows=[r for r in rows if not (r.get("slot")=="bow" and r.get("name")=="BG3_Longbow_A_1")]
rows.append({"slot":"bow","name":"BG3_Longbow_A_1","mesh":f"{key}/longbow_a_1.meshbin","maps":[{"msk":f"{key}/longbow_a_1_msk.dds"}]})
catalog_path.write_text(json.dumps(rows,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
print("id",key,"rows",len(rows),"folder",folder)
for p in sorted(folder.iterdir()): print(p.name,p.stat().st_size)

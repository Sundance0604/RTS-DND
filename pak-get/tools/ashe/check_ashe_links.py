from pathlib import Path
import os,re
root=str(Path(__file__).resolve().parents[3] / "pak-get")
files=[os.path.join(root,"README.md"),os.path.join(root,"LOLBIND","README.md"),os.path.join(root,"LOLBIND","ashe","README.md"),os.path.join(root,"LOLBIND","ashe","bow","PROVENANCE.md")]
for path in files:
    text=open(path,encoding="utf-8").read()
    bad=[]
    for m in re.finditer(r"!?\[[^\]]*\]\(([^)]+)\)",text):
        target=m.group(1).strip()
        if target.startswith(("http://","https://","#")): continue
        target=target.split()[0]
        resolve=os.path.normpath(os.path.join(os.path.dirname(path),target))
        if not os.path.exists(resolve): bad.append(target)
    print(os.path.relpath(path,root), "OK" if not bad else "MISSING "+repr(bad))
print("package files", sum(len(fs) for _,_,fs in os.walk(os.path.join(root,"LOLBIND","ashe"))))
import glob
print("review", os.path.exists(os.path.join(root,"LOLBIND","ashe","ashe-review.png")))
print("contact", os.path.exists(os.path.join(root,"LOLBIND","ashe","ashe-contact.png")))
print("copy review", os.path.exists(os.path.join(root,"godot_warcraft3-copy",".local","motion","ashe-review.png")))
print("copy source", os.path.exists(os.path.join(root,"godot_warcraft3-copy",".local","motion","ashe-source.glb")))

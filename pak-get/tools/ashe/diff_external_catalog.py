from pathlib import Path
import json
a=open(str(Path(__file__).resolve().parents[3] / "godot_warcraft3/.local/motion/equipment/catalog.json"),encoding="utf-8-sig").read()
b=open(str(Path(__file__).resolve().parents[3] / "pak-get/backups/ashe-before/.local__motion__equipment__catalog.json"),encoding="utf-8-sig").read()
print("len",len(a),len(b),"equal",a==b)
if a!=b:
    n=min(len(a),len(b)); first=next((i for i in range(n) if a[i]!=b[i]), n)
    print("first diff at",first)
    print("external:",repr(a[max(0,first-80):first+120]))
    print("backup  :",repr(b[max(0,first-80):first+120]))
    da,db=json.loads(a),json.loads(b)
    print("parsed equal",da==db,"rows",len(da),len(db))
    if da!=db:
        for i,(x,y) in enumerate(zip(da,db)):
            if x!=y:
                print("row",i,"differs")
                keys=set(x)|set(y)
                for k in sorted(keys):
                    if x.get(k)!=y.get(k):
                        print("  ",k,repr(y.get(k))[:160],"->",repr(x.get(k))[:160])

import struct
from pathlib import Path
import numpy as np
raw=(Path(__file__).resolve().parents[3] / "pak-get/tools/arrow_work/WPN_ARR_Arrow_Normal_A.meshbin").read_bytes(); pos=0
def ri():
    global pos
    v=struct.unpack_from("<i",raw,pos)[0]; pos+=4; return v
n_mesh=ri(); print("meshes",n_mesh)
for mi in range(n_mesh):
    n=ri(); P=np.frombuffer(raw,dtype="<f4",count=n*3,offset=pos).reshape(n,3).copy(); pos+=n*12+n*12+n*8+n*16
    ic=ri(); pos+=ic*4
    print("mesh",mi,"verts",n,"x",P[:,0].min(),P[:,0].max())
    if n>100:
        for lo,hi in [(-0.47,-0.40),(-0.40,-0.30),(-0.30,-0.20),(0.20,0.30),(0.30,0.40),(0.40,0.45)]:
            s=P[(P[:,0]>=lo)&(P[:,0]<=hi)]
            if len(s): print(f"  x {lo:+.2f}..{hi:+.2f} n={len(s):3d} y {s[:,1].min():+.3f}..{s[:,1].max():+.3f} z {s[:,2].min():+.3f}..{s[:,2].max():+.3f}")

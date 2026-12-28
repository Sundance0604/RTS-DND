import struct
from pathlib import Path
import numpy as np
raw=(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin").read_bytes(); pos=0
def ri():
    global pos
    v=struct.unpack_from("<i",raw,pos)[0]; pos+=4; return v
ri(); n=ri(); P=np.frombuffer(raw,dtype="<f4",count=n*3,offset=pos).reshape(n,3).copy()
print("verts",n)
# recenter at handle centre used in equipment.gd
Q=P-np.array([-0.0735,0.027,0.0])
print("slice around grip (recentred):")
for lo,hi in [(-0.02,0.02),(-0.04,0.04),(-0.06,0.06),(-0.09,0.09),(-0.13,0.13),(-0.18,0.18)]:
    sel=Q[(Q[:,2]>=lo)&(Q[:,2]<=hi)]
    if len(sel)==0: continue
    print(f" z {lo:+.2f}..{hi:+.2f} n={len(sel):4d} x {sel[:,0].min():+.4f}..{sel[:,0].max():+.4f} ({sel[:,0].max()-sel[:,0].min():.4f})  y {sel[:,1].min():+.4f}..{sel[:,1].max():+.4f} ({sel[:,1].max()-sel[:,1].min():.4f})")
# strip the string components: exclude vertices belonging to long thin components (the removed set) by re-running removal logic quickly
from collections import deque
# need indices; re-read file fully
pos=0; ri(); n=ri(); pos+=n*12+n*12+n*8+n*16; ic=ri(); I=np.frombuffer(raw,dtype="<i4",count=ic,offset=pos).reshape(-1,3).copy()
adj=[[] for _ in range(n)]
for a,b,c in I:
    for u,v in ((a,b),(b,c),(c,a)): adj[u].append(v); adj[v].append(u)
seen=np.zeros(n,bool); keep=np.ones(n,bool)
for s in range(n):
    if seen[s]: continue
    q=deque([s]); seen[s]=True; mem=[]
    while q:
        v=q.popleft(); mem.append(v)
        for w in adj[v]:
            if not seen[w]: seen[w]=True; q.append(w)
    pts=P[mem]; mn=pts.min(0); mx=pts.max(0)
    # same criterion as make_bow_body: near string plane + thin + long? print components near x>0.15
    if mn[0]>0.15 and (mx[1]-mn[1])<0.012 and (mx[2]-mn[2])>0.2:
        keep[mem]=False
print("body only, recentred:")
for lo,hi in [(-0.02,0.02),(-0.04,0.04),(-0.06,0.06),(-0.09,0.09)]:
    sel=Q[(Q[:,2]>=lo)&(Q[:,2]<=hi)&keep]
    print(f" z {lo:+.2f}..{hi:+.2f} n={len(sel):4d} x {sel[:,0].min():+.4f}..{sel[:,0].max():+.4f}  y {sel[:,1].min():+.4f}..{sel[:,1].max():+.4f}")
# components 0..3 of body-only? print extents of all kept components with |z| spanning 0
print("kept components containing z=0 (|z|<0.03):")
seen=np.zeros(n,bool)
for s in range(n):
    if seen[s] or not keep[s]: continue
    q=deque([s]); seen[s]=True; mem=[]
    while q:
        v=q.popleft(); mem.append(v)
        for w in adj[v]:
            if not seen[w] and keep[w]: seen[w]=True; q.append(w)
    pts=Q[mem]
    if pts[:,2].min()<-0.03 and pts[:,2].max()>0.03:
        mn=pts.min(0); mx=pts.max(0)
        print(f"  n={len(mem):4d} x {mn[0]:+.4f}..{mx[0]:+.4f} y {mn[1]:+.4f}..{mx[1]:+.4f} z {mn[2]:+.4f}..{mx[2]:+.4f}")

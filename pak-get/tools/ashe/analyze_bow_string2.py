import struct
from collections import deque
from pathlib import Path
import numpy as np
raw=(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin").read_bytes(); pos=0
def ri():
    global pos
    v=struct.unpack_from('<i',raw,pos)[0]; pos+=4; return v
mi=ri(); n=ri(); P=np.frombuffer(raw,dtype='<f4',count=n*3,offset=pos).reshape(n,3).copy(); pos+=n*12+ n*12+n*8+n*16; ic=ri(); I=np.frombuffer(raw,dtype='<i4',count=ic,offset=pos).reshape(-1,3).copy()
adj=[[] for _ in range(n)]
for a,b,c in I:
    for u,v in ((a,b),(b,c),(c,a)): adj[u].append(v); adj[v].append(u)
seen=np.zeros(n,bool); comps=[]
for s in range(n):
    if seen[s]: continue
    q=deque([s]); seen[s]=True; mem=[]
    while q:
        v=q.popleft(); mem.append(v)
        for w in adj[v]:
            if not seen[w]: seen[w]=True; q.append(w)
    comps.append(mem)
for ci,in_ in enumerate(comps):
    pts=P[in_]; mn=pts.min(0); mx=pts.max(0); sz=mx-mn
    if mn[0]>0.15 and sz[1]<0.012:
        print(f'comp {ci}: verts={len(in_)} x=({mn[0]:.3f},{mx[0]:.3f}) y=({mn[1]:.3f},{mx[1]:.3f}) z=({mn[2]:.3f},{mx[2]:.3f})')

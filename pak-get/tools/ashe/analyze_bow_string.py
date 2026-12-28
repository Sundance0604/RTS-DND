import struct
from collections import deque
from pathlib import Path
import numpy as np
path=(Path(__file__).resolve().parents[3] / "pak-get/tools/bow_work/WPN_HUM_Longbow_A_1.meshbin")
raw=path.read_bytes(); pos=0
def ri():
    global pos
    v=struct.unpack_from('<i',raw,pos)[0]; pos+=4; return v
meshes=ri()
for mi in range(meshes):
    n=ri(); P=np.frombuffer(raw,dtype='<f4',count=n*3,offset=pos).reshape(n,3).copy(); pos+=n*12
    pos+=n*12; pos+=n*8; pos+=n*16
    ic=ri(); I=np.frombuffer(raw,dtype='<i4',count=ic,offset=pos).reshape(-1,3).copy(); pos+=ic*4
    adj=[[] for _ in range(n)]
    for a,b,c in I:
        for u,v in ((a,b),(b,c),(c,a)):
            adj[u].append(v); adj[v].append(u)
    seen=np.zeros(n,dtype=bool); comps=[]
    for s in range(n):
        if seen[s]: continue
        q=deque([s]); seen[s]=True; mem=[]
        while q:
            v=q.popleft(); mem.append(v)
            for w in adj[v]:
                if not seen[w]: seen[w]=True; q.append(w)
        comps.append(mem)
    stats=[]
    for ci,in_ in enumerate(comps):
        pts=P[in_]; mn=pts.min(axis=0); mx=pts.max(axis=0); sz=mx-mn
        stats.append((ci,len(in_),sz,mn,mx))
    # Longest Z extents
    print('Longest Z components:')
    for ci,nv,sz,mn,mx in sorted(stats,key=lambda t:t[2][2],reverse=True)[:20]:
        print(f' comp {ci}: verts={nv} x=({mn[0]:.3f},{mx[0]:.3f}) y=({mn[1]:.3f},{mx[1]:.3f}) z=({mn[2]:.3f},{mx[2]:.3f}) size=({sz[0]:.3f},{sz[1]:.3f},{sz[2]:.3f})')
    # String-like
    print('Thin/long components (z extent > .5 or y extent < .01):')
    for ci,nv,sz,mn,mx in sorted(stats,key=lambda t:t[0]):
        if sz[2]>.5 or (max(sz[0],sz[2])>.2 and sz[1]<.01):
            print(f' comp {ci}: verts={nv} x=({mn[0]:.3f},{mx[0]:.3f}) y=({mn[1]:.3f},{mx[1]:.3f}) z=({mn[2]:.3f},{mx[2]:.3f}) size=({sz[0]:.3f},{sz[1]:.3f},{sz[2]:.3f})')

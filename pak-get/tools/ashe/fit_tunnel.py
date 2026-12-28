import numpy as np
# piece-local (old origin) finger joints measured in Idle
fingers={
 "Index":[(-0.065,-0.002,-0.031),(-0.053,0.032,-0.041),(-0.068,0.042,-0.033)],
 "Middle":[(-0.055,-0.008,-0.011),(-0.038,0.031,-0.015),(-0.055,0.044,-0.002)],
 "Ring":[(-0.045,-0.004,0.009),(-0.027,0.028,0.009),(-0.041,0.037,0.023)],
 "Pinky":[(-0.043,-0.002,0.029),(-0.029,0.021,0.035),(-0.037,0.026,0.047)],
}
cent=[]
for name,(a,b,c) in fingers.items():
    a,b,c=map(np.array,(a,b,c))
    # circumcentre in the plane spanned by (b-a),(c-a)
    u=b-a; v=c-a
    n=np.cross(u,v); n=n/np.linalg.norm(n)
    def solve_plane(p,q):
        # p,q in plane; find centre c0 s.t. |c0-a|^2=|c0-p|^2 etc.
        A=np.array([[2*(p-a) @ u, 2*(p-a) @ v],[2*(q-a) @ u, 2*(q-a) @ v]])
        rhs=np.array([p@p-a@a,q@q-a@a])
        return np.linalg.solve(A,rhs)
    cu,cv=solve_plane(b,c)
    centre=a+cu*u+cv*v
    r=np.linalg.norm(centre-a)
    cent.append(centre)
    print(f"{name:6s} centre=({centre[0]:+.4f},{centre[1]:+.4f},{centre[2]:+.4f}) r={r:.4f}")
cent=np.array(cent)
# fit x = a z + b, y = c z + d
A=np.vstack([cent[:,2],np.ones(len(cent))]).T
ax,bx=np.linalg.lstsq(A,cent[:,0],rcond=None)[0]
ay,by=np.linalg.lstsq(A,cent[:,1],rcond=None)[0]
print(f"tunnel axis: dx/dz={ax:.3f} dy/dz={ay:.3f}; at z=0 -> T=({bx:+.4f},{by:+.4f},0)")
print("waist centre W=(-0.0433,+0.0270) ; T-W=",f"({bx+0.0433:+.4f},{by-0.0270:+.4f})")
print("mean radius",np.linalg.norm(cent-np.array([ax*cent[:,2]+bx,ay*cent[:,2]+by,cent[:,2]]),axis=1).mean())

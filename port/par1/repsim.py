#!/usr/bin/env python3
"""gow2-par1: replicated-VU-memory two-executor bound on a partest PAR_TRACE (port/nat32/par/par_vif_*.txt).
Both executors apply every VIF gap (cost P each) to their own VU memory image; each runs only its own runs
(policy: by header buffer = exec, or alternate objects); a run waits for an earlier run of the other executor at
distance d<=3 whose live write it reads (bit 2) -> optimistic (deps at d>3 ignored). Cross-core patch cost X x run.
usage: repsim.py <trace> [P=0.18] [X=0.1] [M=1.0 helper slowdown] [policy hdr|obj2]"""
import sys
def load(p):
    rs=[]
    for ln in open(p):
        f=ln.split(); rs.append((int(f[1]),int(f[3]),float(f[4]),[int(x) for x in f[6:9]]))
    return rs
rs=load(sys.argv[1]); P=float(sys.argv[2]) if len(sys.argv)>2 else 0.18; X=float(sys.argv[3]) if len(sys.argv)>3 else 0.1
M=float(sys.argv[4]) if len(sys.argv)>4 else 1.0; pol=sys.argv[5] if len(sys.argv)>5 else 'hdr'
el=[r[2] for r in rs if r[2]>0]; avg=sum(el)/len(el); Pc=P*avg
serial=sum((r[2] if r[2]>0 else avg)+Pc for r in rs)
t=[0.0,0.0]; end=[]; ex=[]; obj=0; prevh=None; busy=[0.0,0.0]; cross=0
for k,(kind,h,ns,bits) in enumerate(rs):
    c=ns if ns>0 else avg
    if pol=='hdr': e=h if h>=0 else 0
    else:
        if h!=prevh: obj+=1
        prevh=h; e=obj&1
    if kind<0: e=0
    dep=0.0; nx=0
    for d in range(1,4):
        j=k-d
        if j<0: break
        b=bits[d-1]
        if kind<0 or rs[j][0]<0: b|=2
        if ex[j]!=e and (b&2): dep=max(dep,end[j]); nx+=1
    for q in (0,1): t[q]+=Pc*(1.0 if q==0 else M)   # every executor applies gap k
    busy[0]+=Pc; busy[1]+=Pc*M
    cost=c*(1.0 if e==0 else M)+nx*X*avg
    t[e]=max(t[e],dep)+cost; busy[e]+=cost; cross+=nx
    end.append(t[e]); ex.append(e)
span=max(t)
print(f"{pol} P{P} X{X} M{M}: serial {serial/1e6:.2f} ms  two {span/1e6:.2f} ms ({100*(1-span/serial):.1f} % less)  exec1 runs {ex.count(1)}/{len(rs)} cross-deps {cross}  busy0 {100*busy[0]/span:.0f}% busy1 {100*busy[1]/span:.0f}%")

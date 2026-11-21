#!/usr/bin/env python3
"""gow2-nat35: per-symbol samples of one pcs file in a time window. usage: symprof.py <pcs.gz> <syms.gz (nm -C --defined-only -n)> <lo_ms> <hi_ms> <frames> [regex] [N=60]"""
import sys,gzip,bisect,collections,re
pcs,sp,lo,hi,fr=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]),float(sys.argv[5])
rx=re.compile(sys.argv[6]) if len(sys.argv)>6 and sys.argv[6] else None
N=int(sys.argv[7]) if len(sys.argv)>7 else 60
s=[]
for l in gzip.open(sp,'rt',errors='replace'):
    q=l.rstrip('\n').split(' ',2)
    if len(q)==3 and q[1] in 'tTwW': s.append((int(q[0],16),q[2]))
s.sort(); ad=[x[0] for x in s]
h=collections.Counter();use=False;win=0;tot=0
for l in gzip.open(pcs,'rt'):
    p=l.split()
    if not p: continue
    if p[0]=='w': use=lo<=int(p[1])<=hi; win+=use; continue
    if use and p[0]!='c':
        a=int(p[0],16);i=bisect.bisect_right(ad,a)-1;h[s[i][1] if i>=0 else '?']+=int(p[1]);tot+=int(p[1])
ms=win*5000.0/tot/fr  # ms per frame per sample
sel=[(k,v) for k,v in h.most_common() if not rx or rx.search(k)]
print('samples',tot,'windows',win,'selected total %.3f ms/f'%(sum(v for k,v in sel)*ms))
for k,v in sel[:N]: print('%6.3f ms/f %5.2f%% %s'%(v*ms,100*v/tot,k[:120]))

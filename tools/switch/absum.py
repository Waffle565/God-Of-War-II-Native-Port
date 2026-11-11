# In-run A/B summary (agent gow2-body): GOW_BODY_AB=1 flips vu1hle::g_ab per [vu1nat-run] window; per family / nmisc kind,
# us per run of the ab0 (old form) and ab1 (new form) windows. usage: python -I tools/switch/absum.py <log.txt>...
# per-window [vu1nat-run] family us grouped by the [body-ab] line that follows; fight windows = native ms >= 3500
# --tag=vskip-ab: group by GOW_VSKIP=a's [vskip-ab] lines instead (gow2-gpu2); 'all' = native + recompiled + other
# entries + decline ms per run (every VU1 ms of the worker but VIF)
import re,sys,collections
args=sys.argv[1:]; tag='body-ab'
if args and args[0].startswith('--tag='): tag=args.pop(0)[6:]
for path in args:
    L=open(path,encoding='utf-8',errors='replace').read().splitlines()
    pend=None; allms=[0.0,0.0]; G={0:collections.defaultdict(lambda:[0,0.0]),1:collections.defaultdict(lambda:[0,0.0])}; nw=[0,0]; tot=[[0,0.0],[0,0.0]]
    for l in L:
        if l.startswith('[vu1nat-run]'):
            m=re.search(r'native (\d+) runs ([\d.]+) ms',l)
            if not m: continue
            a=re.search(r'recompiled \d+ runs ([\d.]+) ms \+ other entries \d+ runs ([\d.]+) ms .*decline attempts ([\d.]+) ms',l)
            pend=(l,int(m.group(1)),float(m.group(2)),sum(float(x) for x in a.groups()) if a else 0.0)
        elif l.startswith('['+tag+']') and pend:
            ab=int(l.split('=')[1]); l2,n,ms,oth=pend; pend=None
            if ms<3500 and n<200000: continue
            nw[ab]+=1; tot[ab][0]+=n; tot[ab][1]+=ms; allms[ab]+=ms+oth
            for mm in re.finditer(r'(\w+) nat (\d+) x ([\d.]+) us',l2): g=G[ab][mm.group(1)]; g[0]+=int(mm.group(2)); g[1]+=int(mm.group(2))*float(mm.group(3))
            mi=re.search(r'misc by entry:(.*)',l2)
            if mi:
                for mm in re.finditer(r'(part|kind\d+) (\d+) x ([\d.]+) us',mi.group(1)): g=G[ab]['k'+mm.group(1)]; g[0]+=int(mm.group(2)); g[1]+=int(mm.group(2))*float(mm.group(3))
    print(path.split('/')[-2], 'windows ab0 %d ab1 %d; native us/run ab0 %.2f ab1 %.2f'%(nw[0],nw[1],tot[0][1]*1e3/max(1,tot[0][0]),tot[1][1]*1e3/max(1,tot[1][0])))
    print('  all VU1 us per native run: ab0 %.2f ab1 %.2f'%(allms[0]*1e3/max(1,tot[0][0]),allms[1]*1e3/max(1,tot[1][0])))
    keys=sorted(set(G[0])|set(G[1]),key=lambda k:-G[0][k][1])[:12]
    for k in keys:
        a=G[0][k];b=G[1][k]
        if a[0] and b[0]: print('  %-10s ab0 %7d x %6.2f  ab1 %7d x %6.2f  %+.1f%%'%(k,a[0],a[1]/a[0],b[0],b[1]/b[0],100*(b[1]/b[0])/(a[1]/a[0])-100))

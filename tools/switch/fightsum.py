# Fight-window summary of GoW II Switch logs (agent gow2-lev): windows with GSWorker job_ms >= 95 %, fps, us per run,
# worker ms per frame, [vu1nat-fine] and per-family us. usage: python -I tools/switch/fightsum.py <log.txt>...
import re,sys,collections
def fam(line):
    d={}
    for m in re.finditer(r'(\w+) nat (\d+) x ([\d.]+) us',line): d[m.group(1)]=(int(m.group(2)),float(m.group(3)))
    m=re.search(r'misc by entry:(.*)',line)
    if m:
        for mm in re.finditer(r'(part|kind\d+) (\d+) x ([\d.]+) us',m.group(1)): d[mm.group(1)]=(int(mm.group(2)),float(mm.group(3)))
    return d
for path in sys.argv[1:]:
    L=open(path,encoding='utf-8',errors='replace').read().splitlines()
    fps=None; rows=[]; famacc=collections.defaultdict(lambda:[0,0.0]); fine=[0,0,0,0,0]
    cur=None
    for l in L:
        if l.startswith('[gs-hw-present]'):
            m=re.search(r'full=(\d+)',l); fps=int(m.group(1))/5.0
        elif l.startswith('[gsw-split]'):
            f=dict(re.findall(r'(\w+)=([\d.]+)',l)); w=float(f['window'])*1000
            cur=float(f['job_ms'])>=0.95*w
            if cur: rows.append((fps,float(f['vu_ms']),float(f['vif_ms']),int(f['runs'])))
        elif l.startswith('[vu1nat-run] window') and cur:
            for k,(n,us) in fam(l).items(): famacc[k][0]+=n; famacc[k][1]+=n*us
        elif l.startswith('[vu1nat-fine]') and cur:
            m=re.search(r'runs (\d+) pre_ms ([\d.]+) state_ms ([\d.]+) body_ms ([\d.]+) post_ms ([\d.]+)',l)
            if m:
                for i in range(5): fine[i]+=float(m.group(i+1))
    if not rows: print(path,'no fight windows'); continue
    fp=[r[0] for r in rows if r[0] is not None]
    vu=sum(r[1] for r in rows); vif=sum(r[2] for r in rows); runs=sum(r[3] for r in rows)
    frames=sum(fp)*5
    print(f'# {path}: {len(rows)} fight windows, fps avg {sum(fp)/len(fp):.1f} (min {min(fp):.1f} max {max(fp):.1f})')
    print(f'  per run: vu {1000*vu/runs:.2f} us, vif {1000*vif/runs:.2f} us; runs/frame {runs/frames:.0f}; worker ms/frame {(vu+vif)/frames:.2f} (vu {vu/frames:.2f} vif {vif/frames:.2f})')
    if fine[0]: print(f'  fine us/run: pre {1000*fine[1]/fine[0]:.3f} state {1000*fine[2]/fine[0]:.3f} body {1000*fine[3]/fine[0]:.2f} post {1000*fine[4]/fine[0]:.3f}')
    print('  '+'; '.join(f'{k} {v[0]//len(rows)}/w {v[1]/v[0]:.2f}us' for k,v in sorted(famacc.items(),key=lambda x:-x[1][1])[:12] if v[0]))

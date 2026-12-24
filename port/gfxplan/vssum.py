"""gfx-plan: GPU draw time per vertex stage ([gs-dk-gpu-vs], top-10 per window) in the fight window t in (105, 330] of a
GOW_DK_GPU_TIME=1 console run, per frame. usage: python -I port/gfxplan/vssum.py <run dir>..."""
import os, re, sys
def kv(l): return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', l)}
for d in sys.argv[1:]:
    cur, wins = {}, []
    for ln in open(os.path.join(d,'log.txt'), encoding='utf-8', errors='replace'):
        if ln.startswith('[gs-dk] draws='): cur['dk']=kv(ln)
        elif ln.startswith('[gs-dk-gpu-vs]'):
            cur['vs']={k:(float(a),float(b)) for k,a,b in re.findall(r'(\w+)=([\d.]+)/([\d.]+)M', ln)}
        elif ln.startswith('[gow-perf]'):
            wins.append((kv(ln).get('t',0.0),cur)); cur={}
    sel=[w for t,w in wins if 105<t<=330 and 'dk' in w and 'vs' in w]
    pres=sum(w['dk'].get('presents',0) for w in sel)
    tot={}
    for w in sel:
        for k,(ms,mf) in w['vs'].items():
            a=tot.setdefault(k,[0,0,0]); a[0]+=ms; a[1]+=mf; a[2]+=1
    print(d, len(sel), 'w')
    for k,(ms,mf,n) in sorted(tot.items(), key=lambda x:-x[1][0]):
        print(f'  {k} {ms/pres:.2f} ms/f  {mf/pres:.3f} Mfrag/f  in {n} win  ns/frag {ms*1e6/(mf*1e6):.2f}')

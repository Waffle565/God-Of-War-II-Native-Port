"""sw-clk3: content-normalised loads of fight runs (5 s windows, t in (105, 330]): GS worker ms per 1000 VU runs
([gsw-split] job_ms / runs), GS thread CPU (busy_ms - [gs-dk] wait_ms) us per draw, GPU busy us per draw; with the raw
ms/f. The fight's content (how many enemies / effects) changes from run to run; per unit of work the loads move less.
usage: python -I port/clk3/content.py <run dirs>   (prints one row per run; -s: also pooled SDs over the label groups
given as label=dir,dir,... arguments)"""
import os, re, sys, statistics as st
def kv(l): return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', l)}
def run(d):
    cur = {}; s = dict(f=0, job=0, runs=0, gs=0, wait=0, draws=0, gpu=0)
    for l in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        for tag in ('gs-hw-present', 'gsw-split', 'gs-gl', 'gs-dk-gpu'):
            if l.startswith('[' + tag + ']'): cur[tag] = kv(l)
        if l.startswith('[gs-dk] draws='): cur['dk'] = kv(l)
        if l.startswith('[gow-perf]'):
            t = kv(l).get('t', 0)
            if 105 < t <= 330 and all(k in cur for k in ('gs-hw-present', 'gsw-split', 'dk', 'gs-gl', 'gs-dk-gpu')):
                s['f'] += cur['gs-hw-present'].get('full', 0); s['job'] += cur['gsw-split']['job_ms']
                s['runs'] += cur['gsw-split']['runs']; s['gs'] += cur['gs-gl']['busy_ms']; s['wait'] += cur['dk']['wait_ms']
                s['draws'] += cur['dk']['draws']; s['gpu'] += cur['gs-dk-gpu']['busy_ms']
            cur = {}
    f = s['f']
    return dict(worker=s['job'] / f, wk_krun=1000 * s['job'] / s['runs'], gscpu=(s['gs'] - s['wait']) / f,
                gs_us_draw=1000 * (s['gs'] - s['wait']) / s['draws'], gpu=s['gpu'] / f, gpu_us_draw=1000 * s['gpu'] / s['draws'],
                runs_f=s['runs'] / f, draws_f=s['draws'] / f)
K = ['worker', 'wk_krun', 'gscpu', 'gs_us_draw', 'gpu', 'gpu_us_draw', 'runs_f', 'draws_f']
groups = [a for a in sys.argv[1:] if '=' in a]
for d in [a for a in sys.argv[1:] if '=' not in a and a != '-s']:
    r = run(d); print(os.path.basename(os.path.dirname(os.path.normpath(d))), ' '.join(f'{k} {r[k]:.3f}' for k in K))
if groups:
    acc = {k: [0.0, 0] for k in K}
    for g in groups:
        lab, ds = g.split('=', 1); rs = [run(d) for d in ds.split(',')]
        print(lab, ' '.join(f'{k} {st.mean([r[k] for r in rs]):.3f}' for k in K))
        for k in K:
            v = [r[k] / st.mean([q[k] for q in rs]) for r in rs]  # relative
            acc[k][0] += st.variance(v) * (len(v) - 1); acc[k][1] += len(v) - 1
    print('pooled relative SD %:', ' '.join(f'{k} {100 * (a / n) ** 0.5:.1f}' for k, (a, n) in acc.items()))

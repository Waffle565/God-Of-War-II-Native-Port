# gpu-sh16: [gsw-split] sums over report windows a..b (5 s each; default 20..60 = t 100-300 s): worker us per run
import re, sys
a, b = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (20, 60)
rows = [dict(re.findall(r'(\w+)=([\d.]+)', l)) for l in open(sys.argv[1], encoding='utf-8', errors='replace') if l.startswith('[gsw-split]')]
w = rows[a:b]
s = lambda k: sum(float(r.get(k, 0)) for r in w)
runs = s('runs')
print(f"windows {len(w)} runs {int(runs)} job us/run {s('job_ms')*1000/runs:.3f} vif {s('vif_ms')*1000/runs:.3f} vu {s('vu_ms')*1000/runs:.3f} job ms/5s {s('job_ms')/len(w):.1f}")

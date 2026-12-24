"""sw-ab3 (copy of port/ab2/gpusum.py): GPU time per frame in the fight window of a GOW_DK_GPU_TIME=1 console run. absum.py's windowing (the
lines before a [gow-perf] line belong to it, t in (105, 330]); per frame = sum of the [gs-dk-gpu] spans / sum of the
[gs-dk] presents. Also the GS thread's GPU fence waits ([gs-dk] waits / wait_ms) per frame.
usage: python -I port/ab3/gpusum.py <run dir>..."""
import os
import re
import sys


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


for d in sys.argv[1:]:
    p = os.path.join(d, 'log.txt')
    cur, wins = {}, []
    for ln in open(p, encoding='utf-8', errors='replace'):
        if ln.startswith('[gs-dk] draws='):
            cur['dk'] = kv(ln)
        elif ln.startswith('[gs-dk-gpu] '):
            cur['gpu'] = kv(ln)
        elif ln.startswith('[gow-perf]'):
            wins.append((kv(ln).get('t', 0.0), cur)); cur = {}
    sel = [w for t, w in wins if 105.0 < t <= 330.0 and 'dk' in w and 'gpu' in w]
    pres = sum(w['dk'].get('presents', 0) for w in sel)
    if not pres:
        print(f'{d}: no GPU windows'); continue
    keys = sorted({k for w in sel for k in w['gpu']}, key=lambda k: -sum(w['gpu'].get(k, 0) for w in sel))
    spans = ' '.join(f"{k}={sum(w['gpu'].get(k, 0) for w in sel) / pres:.2f}" for k in keys
                     if sum(w['gpu'].get(k, 0) for w in sel) / pres >= 0.05)
    dk = lambda k: sum(w['dk'].get(k, 0) for w in sel) / pres  # noqa: E731
    print(f"{os.path.basename(os.path.dirname(d.rstrip('/')))}/{os.path.basename(d)}: {len(sel)}w presents {pres:.0f} "
          f"fps {pres / (5.0 * len(sel)):.1f} | GPU ms/f {spans} | draws/f {dk('draws'):.0f} fence waits/f "
          f"{dk('waits'):.2f} wait_ms/f {dk('wait_ms'):.2f}")

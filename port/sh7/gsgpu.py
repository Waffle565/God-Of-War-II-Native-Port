#!/usr/bin/env python3
"""GOW_GS_GPU_TIME=2 summary: python gsgpu.py log.txt [first_window last_window]
Pairs each [gs-gpu] line with the [gs-dk] presents of the same 5 s window; prints per-window busy ms/f and the mean per
kind over the chosen windows (ms/f, spans/f, box Kpx/f, fragments K/f, vertex shader invocations K/f, ns per vertex)."""
import re, sys
from collections import defaultdict
lines = open(sys.argv[1], errors='replace').read().splitlines()
wins = []; pres = None
for ln in lines:
    m = re.match(r'\[gs-dk\] draws=\d+ submits=\d+ presents=(\d+)', ln)
    if m: pres = int(m.group(1))
    if ln.startswith('[gs-gpu] window='):
        kinds = {}
        for k, ms, n, a, f, v in re.findall(r' (\S+?)=([\d.]+)ms/(\d+)/(\d+)Kpx(?:/f(\d+)K/v(\d+)K)?', ln):
            kinds[k] = (float(ms), int(n), int(a), int(f or 0), int(v or 0))
        tot = float(re.search(r'gpu_ms=([\d.]+)', ln).group(1))
        wins.append((pres, tot, kinds))
lo, hi = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (0, len(wins) - 1)
for i, (p, tot, k) in enumerate(wins):
    if p: print(f"w{i} pres={p} gpu_ms/f={tot/p:.2f} top={max(k, key=lambda x: k[x][0]) if k else '-'}")
acc = defaultdict(lambda: [0.0, 0, 0, 0, 0]); frames = 0
for p, tot, k in wins[lo:hi + 1]:
    if not p: continue
    frames += p
    for name, v in k.items():
        for j in range(5): acc[name][j] += v[j]
print(f"windows {lo}-{hi}, {frames} frames")
for name, v in sorted(acc.items(), key=lambda x: -x[1][0]):
    ms = v[0] / frames
    if ms < 0.05: continue
    nsv = (v[0] * 1e6 / (v[4] * 1024)) if v[4] else 0
    print(f"  {name:14s} {ms:6.2f} ms/f  spans {v[1]/frames:6.0f}  box {v[2]/frames:7.0f}K  frag {v[3]/frames:6.0f}K  vs {v[4]/frames:6.0f}K  {nsv:5.1f} ns/v")

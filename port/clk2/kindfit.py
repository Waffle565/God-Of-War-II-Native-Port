"""sw-clk2: fragment / vertex split estimate from a GOW_GS_GPU_TIME=2 log ([gs-gpu] spans per draw kind with fragment and
vertex shader invocation counts), fight window t in (105, 330] s. Per kind: ms/f, M fragments/f, K vertices/f; then a
least-squares fit over all (window, draw kind) cells: ms = a x Mfrag + b x Kvert (no intercept), separately for the
mesh kinds (letter M) and the other draw kinds. Spans are end-of-pipe to end-of-pipe (gs_hw_backend.cpp GpuTimer), so
a span also holds whatever the GPU still had queued from before it: the fit is an estimate, not a measurement.
usage: python -I port/clk2/kindfit.py <run dir>"""
import os
import re
import sys
from collections import defaultdict

d = sys.argv[1]
cells, cur, wins = [], [], []
pres_of = []
pres = 0
for l in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
    if l.startswith('[gs-gpu] '):
        cur = re.findall(r' ([\w:]+)=([\d.]+)ms/(\d+)/(\d+)Kpx/f(\d+)K/v(\d+)K', l)
    elif l.startswith('[gs-dk] draws='):
        pres = int(re.search(r'presents=(\d+)', l).group(1))
    elif l.startswith('[gow-perf]'):
        t = float(re.search(r'\bt=([\d.]+)', l).group(1))
        if cur and 105.0 < t <= 330.0:
            wins.append((pres, cur))
        cur = []
P = sum(p for p, _ in wins)
tot = defaultdict(lambda: [0.0, 0.0, 0.0])
for p, rows in wins:
    for k, ms, n, px, f, v in rows:
        e = tot[k]; e[0] += float(ms); e[1] += int(f) / 1024.0; e[2] += int(v)
print(f"{d}: {len(wins)} windows, {P} presents")
print("kind            ms/f   Mfrag/f  Kvert/f  ns/frag")
for k, (ms, mf, kv) in sorted(tot.items(), key=lambda x: -x[1][0])[:16]:
    print(f"{k:14} {ms / P:6.2f}  {mf / P:7.3f}  {kv / P:7.1f}  {ms / mf if mf else 0:6.2f}")


def fit(pick):
    sff = sfv = svv = sfy = svy = 0.0
    for p, rows in wins:
        for k, ms, n, px, f, v in rows:
            if not k.startswith('draw') or not pick(k):
                continue
            F, V, y = int(f) / 1024.0 / p, int(v) / p, float(ms) / p  # M frag, K vert, ms per frame
            sff += F * F; sfv += F * V; svv += V * V; sfy += F * y; svy += V * y
    det = sff * svv - sfv * sfv
    a = (sfy * svv - svy * sfv) / det; b = (svy * sff - sfy * sfv) / det
    return a, b


for name, pick in (('mesh (M)', lambda k: 'M' in k.split(':')[-1] and ':' in k), ('other draws', lambda k: not (':' in k and 'M' in k.split(':')[-1]))):
    a, b = fit(pick)
    F = sum(v[1] for k, v in tot.items() if k.startswith('draw') and pick(k)) / P
    V = sum(v[2] for k, v in tot.items() if k.startswith('draw') and pick(k)) / P
    T = sum(v[0] for k, v in tot.items() if k.startswith('draw') and pick(k)) / P
    print(f"{name}: {T:.2f} ms/f, {F:.3f} M frag, {V:.0f} K vert; fit {a:.2f} ns/frag, {b * 1e3:.2f} ns/vert -> fragment {a * F:.2f} + vertex {b * V:.2f} ms/f")

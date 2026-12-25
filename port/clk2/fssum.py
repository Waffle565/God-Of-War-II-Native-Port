"""sw-clk2: GPU draw time by fragment stage from a GOW_DK_GPU_TIME=1 log (the [gs-dk-gpu-prog] top-8 programs per 5 s
window, fight window t in (105, 330] s), joined with the fragment stage's instruction count from
port/gfxplan/stages_comb10.txt. Prints per fragment stage ms/f, M fragments/f, ns/fragment, instructions, and the
ALU-bound prediction instr / (256 lanes x GPU MHz) ns/fragment; then a least-squares fit ns/frag = a + b * instr over
the programs (weighted by time) and what a fragment-ALU model at that slope gives for the whole busy time.
usage: python -I port/clk2/fssum.py <run dir> [GPU MHz, default 307.2]"""
import os
import re
import sys
from collections import defaultdict

d = sys.argv[1]
mhz = float(sys.argv[2]) if len(sys.argv) > 2 else 307.2
here = os.path.dirname(os.path.abspath(__file__))
instr = {}
for l in open(os.path.join(here, '..', 'gfxplan', 'stages_comb10.txt'), encoding='utf-8', errors='replace'):
    p = l.split()
    if len(p) > 2 and p[0] == "frag" and p[2].isdigit():
        instr[p[1][-8:]] = int(p[2])
cur = {}
wins = []
for l in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
    if l.startswith('[gs-dk] draws='):
        cur = {'pres': int(re.search(r'presents=(\d+)', l).group(1))}
    elif l.startswith('[gs-dk-gpu] ') and 'pres' in cur:
        cur['busy'] = float(re.search(r'busy_ms=([\d.]+)', l).group(1))
        cur['draw'] = float((re.search(r' draw=([\d.]+)', l) or re.search(r'()', '0')).group(1) or 0)
    elif l.startswith('[gs-dk-gpu-vs]') and 'busy' in cur:
        cur['vs'] = {(a, b): h for h, a, b in re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M', l)}
    elif l.startswith('[gs-dk-gpu-prog]') and 'busy' in cur:
        cur['prog'] = re.findall(r'p(\d+):(\w+):([0-9a-f]{8})=([\d.]+)/([\d.]+)M', l)
    elif l.startswith('[gow-perf]'):
        t = float(re.search(r'\bt=([\d.]+)', l).group(1))
        if 'prog' in cur:
            wins.append((t, cur))
        cur = {}
sel = [w for t, w in wins if 105.0 < t <= 330.0]
pres = sum(w['pres'] for w in sel)
busy = sum(w['busy'] for w in sel) / pres
draw = sum(w['draw'] for w in sel) / pres
fs = defaultdict(lambda: [0.0, 0.0])
progs = defaultdict(lambda: [0.0, 0.0, ''])
vsof = {}  # program id -> its vertex stage (when the vertex stage's top-10 entry equals the program's own time + fragments)
for w in sel:
    for pid, kind, h, ms, mf in w['prog']:
        if kind != 'draw':
            continue
        fs[h][0] += float(ms); fs[h][1] += float(mf)
        e = progs[pid]; e[0] += float(ms); e[1] += float(mf); e[2] = h
        v = w.get('vs', {}).get((ms, mf))
        if v:
            vsof[pid] = v
cov = sum(v[0] for v in fs.values()) / pres
print(f"{d}: {len(sel)} windows, {pres} presents; busy {busy:.2f} draw {draw:.2f} ms/f; top-8 draw programs cover {cov:.2f} ms/f")
print("fs hash   ms/f  Mfrag/f  ns/frag  instr  ALU-bound ns/frag")
for h, (ms, mf) in sorted(fs.items(), key=lambda x: -x[1][0]):
    i = instr.get(h)
    pred = f"{i / (256 * mhz * 1e-3):.2f}" if i else '-'
    print(f"{h}  {ms / pres:5.2f}  {mf / pres:6.3f}  {ms / mf if mf else 0:6.2f}  {i or '-':>5}  {pred}")
pts = [(instr[h], ms / mf, ms) for pid, (ms, mf, h) in progs.items() if mf and h in instr]
if len(pts) >= 3:
    sw = sum(p[2] for p in pts)
    mx = sum(p[0] * p[2] for p in pts) / sw; my = sum(p[1] * p[2] for p in pts) / sw
    sxx = sum(p[2] * (p[0] - mx) ** 2 for p in pts); sxy = sum(p[2] * (p[0] - mx) * (p[1] - my) for p in pts)
    b = sxy / sxx if sxx else 0.0; a = my - b * mx
    print(f"fit over {len(pts)} programs: ns/frag = {a:.2f} + {b * 1e3:.2f} ps x instr (ALU-bound slope {1e3 / (256 * mhz * 1e-3):.2f} ps/instr)")
    for pid, (ms, mf, h) in sorted(progs.items(), key=lambda x: -x[1][0]):
        if h in instr:
            print(f"  p{pid} vs {vsof.get(pid, '?'):8} fs {h} instr {instr[h]} {ms / pres:.2f} ms/f {mf / pres:.3f} Mfrag/f {ms / mf:.2f} ns/frag")

#!/usr/bin/env python3
"""Per-frame GPU time from a GOW_DK_GPU_TIME log: python gputime.py log.txt [min_draws_per_frame]
Each [gs-dk] line (presents per window) is paired with the [gs-dk-gpu*] lines that follow it."""
import re, sys
from collections import defaultdict
log = open(sys.argv[1], errors='replace').read().splitlines()
presents = None; win = []
cur = None
for ln in log:
    m = re.match(r'\[gs-dk\] draws=(\d+) submits=\d+ presents=(\d+)', ln)
    if m:
        cur = {'draws': int(m.group(1)), 'pres': int(m.group(2))}; continue
    m = re.match(r'\[gs-dk-binds\].*barriers=(\d+)', ln)
    if m and cur is not None: cur['barriers'] = int(m.group(1))
    if ln.startswith('[gs-hw-mesh] gpu batches') and cur is None:
        pass
    if ln.startswith('[gs-dk-gpu] ') and cur is not None:
        cur['gpu'] = {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', ln)}
    elif ln.startswith('[gs-dk-gpu-vs]') and cur is not None:
        cur['vs'] = {k: (float(a), float(b)) for k, a, b in re.findall(r'([0-9a-f]{8})=([\d.]+)/([\d.]+)M', ln)}
    elif ln.startswith('[gs-dk-gpu-prog]') and cur is not None:
        cur['prog'] = re.findall(r'(p\d+):(\w+):([0-9a-f]{8})=([\d.]+)/([\d.]+)M', ln)
        win.append(cur); cur = None
names = {'8dfc0507': 'fam8', '1f84f449': 'fam15', '3b5a0c37': 'plainGS', '55934b47': 'fam13', 'de8b924f': 'fam0',
         'd09ee034': 'shuffle', '00000001': 'scale'}
for i, w in enumerate(win):
    p = max(w['pres'], 1)
    g = w.get('gpu', {})
    s = ' '.join(f"{k}={v/p:.2f}" for k, v in g.items() if v / p >= 0.05)
    vs = ' '.join(f"{names.get(h,h)}={a/p:.2f}/{b/p:.2f}M" for h, (a, b) in w.get('vs', {}).items())
    print(f"w{i} pres={w['pres']} draws/f={w['draws']/p:.0f} bar/f={w.get('barriers',0)/p:.0f} | {s}\n    vs {vs}")

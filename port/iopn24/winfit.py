#!/usr/bin/env python3
# gow2-iopn24: per fight window (GSWorker job >= 95 %), VU us per run against VU1 runs per frame (content, not speed), pooled per build label:
# compares builds at equal content (binned by runs per window). usage: winfit.py <label>=<log.txt> ...
import re, sys, collections
data = collections.defaultdict(list)
for a in sys.argv[1:]:
    lab, path = a.split('=', 1)
    fps = None
    for l in open(path, errors='replace'):
        if l.startswith('[gs-hw-present]'):
            m = re.search(r'full=(\d+)', l); fps = int(m.group(1)) / 5.0
        if l.startswith('[gsw-split]') and fps:
            d = dict(re.findall(r'(\w+)=([\d.]+)', l))
            w = float(d['window']); job = float(d['job_ms']); runs = int(d['runs'])
            if runs and job >= 0.95 * w * 1000:
                data[lab].append((runs / (fps * w), float(d['vu_ms']) * 1000 / runs, float(d['vif_ms']) * 1000 / runs))
bins = list(range(1500, 2400, 50))
labs = sorted(data)
print('runs/frame    ' + '   '.join('%-20s' % l for l in labs))
for lo in bins:
    row = []
    for l in labs:
        xs = [v for r, v, _ in data[l] if lo <= r < lo + 50]
        row.append('%5.2f us (n=%3d)    ' % (sum(xs) / len(xs), len(xs)) if xs else '      -             ')
    print('%7d+      ' % lo + ' '.join(row))
for l in labs:
    xs = data[l]
    print(l, 'windows', len(xs), 'mean runs', int(sum(r for r, _, _ in xs) / len(xs)), 'mean vu us/run %.3f' % (sum(v for _, v, _ in xs) / len(xs)))

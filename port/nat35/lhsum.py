#!/usr/bin/env python3
"""gow2-nat35: fight fps split into light / heavy 5-s windows (log t in [lo, hi], default 105-330). A window is heavy when
its VU1 runs per frame >= H (default 2000), light below; per class: windows, fps (frames / time), worker us per run
(job_ms / runs) and the worker's busy share. usage: lhsum.py [-H n] <run dir or log>..."""
import sys, re, os
args = sys.argv[1:]; H = 2000; lo, hi = 105.0, 330.0
if args[:1] == ['-H']: H = float(args[1]); args = args[2:]
for a in args:
    p = os.path.join(a, 'log.txt') if os.path.isdir(a) else a
    t = None; fps = None; cls = {'light': [0, 0.0, 0.0, 0, 0.0], 'heavy': [0, 0.0, 0.0, 0, 0.0]}
    for l in open(p, encoding='utf-8', errors='replace'):
        if l.startswith('[gow-perf] t='):
            t = float(re.search(r't=([\d.]+)', l).group(1))
        elif l.startswith('[gs-hw-present]'):
            m = re.search(r'full=(\d+)', l); fps = int(m.group(1)) / 5.0 if m else None
        elif l.startswith('[gsw-split]') and t is not None and lo <= t <= hi and fps:
            f = dict(re.findall(r'(\w+)=([\d.]+)', l)); w = float(f['window'])
            runs = int(f['runs']); job = float(f['job_ms'])
            rpf = runs / (fps * w)
            c = cls['heavy' if rpf >= H else 'light']
            c[0] += 1; c[1] += fps * w; c[2] += w; c[3] += runs; c[4] += job
    out = []
    for k in ('light', 'heavy'):
        n, fr, tm, runs, job = cls[k]
        out.append('%s %2d w %5.1f fps %5.2f us/run busy %3.0f%%' % (k, n, fr / tm if tm else 0, 1000 * job / runs if runs else 0, 100 * job / (1000 * tm) if tm else 0))
    print('%-28s %s' % (a[-28:], ' | '.join(out)))

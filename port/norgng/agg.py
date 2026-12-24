"""nor-gng: per-kind skippable share over the census logs (port/norgng/res/m2_*.log, via sum.py) + the worker ms the
skippable runs represent at CPU 1785 / 1581 / 1020 (console worker 16.22 / 17.05 / 24.56 ms/f, performance.md clock
sweep) with the per-kind worker shares below (ESTIMATE: gpu13b's console table, gpu-mesh.md s. 11, Skin / Lit with the
mesh path's -30 %).  usage: python port/norgng/agg.py"""
import glob, os, re, subprocess, sys
H = os.path.dirname(os.path.abspath(__file__))
SHARE = {5: .185, 4: .108, 2: .125, 11: .108, 255: .080, 28: .080, 12: .054, 3: .038, 6: .032, 10: .027, 13: .023, 14: .023}
W = {1785: 16.22, 1581: 17.05, 1020: 24.56}
rows = {}
for f in sorted(glob.glob(os.path.join(H, 'res', 'm2_*.log'))):
    out = subprocess.run([sys.executable, os.path.join(H, 'sum.py'), f], capture_output=True, text=True).stdout
    name = os.path.basename(f)[3:-4]
    for l in out.splitlines():
        m = re.match(r'\s*(\d+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)', l)
        if m:
            rows.setdefault(int(m.group(1)), {})[name] = (float(m.group(2)), float(m.group(3)))
        m = re.match(r'faults: \d+ = ([\d.]+) / s = ([\d.]+) / frame.*hot pages \(max in a window\) (\d+)', l)
        if m:
            print('%-26s faults %7.1f /s %6.2f /frame, hot pages %s' % (name, float(m.group(1)), float(m.group(2)), m.group(3)))
names = sorted({n for r in rows.values() for n in r})
fights = [n for n in names if n.startswith('boss')]
print('\nkind | ' + ' | '.join(n.replace('boss_', '').replace('level_', '') for n in names) + ' | fight mean | runs/f mean')
for k in sorted(SHARE) + [x for x in sorted(rows) if x not in SHARE]:
    r = rows.get(k, {})
    if not r:
        continue
    fm = [r[n][1] for n in fights if n in r]
    rf = [r[n][0] for n in names if n in r]
    print('%4d | ' % k + ' | '.join(('%.1f' % r[n][1]) if n in r else '-' for n in names) +
          ' | %.1f | %.0f' % (sum(fm) / len(fm) if fm else 0, sum(rf) / len(rf)))
print('\nkind  share  fight-mean skip%  skippable worker ms/f at 1785 / 1581 / 1020 (gross; x0.55 = removed by a skip, 13.6)')
tot = {c: 0.0 for c in W}
for k in sorted(SHARE, key=lambda k: -SHARE[k]):
    r = rows.get(k, {})
    fm = [r[n][1] for n in fights if n in r]
    s = sum(fm) / len(fm) / 100 if fm else 0
    ms = {c: SHARE[k] * s * W[c] for c in W}
    for c in W:
        tot[c] += ms[c]
    print('%4d  %4.1f%%  %5.1f  %s' % (k, 100 * SHARE[k], 100 * s, ' / '.join('%.2f' % ms[c] for c in sorted(W, reverse=True))))
print('sum               %s' % ' / '.join('%.2f' % tot[c] for c in sorted(W, reverse=True)))

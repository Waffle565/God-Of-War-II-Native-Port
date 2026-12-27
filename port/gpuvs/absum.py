"""perf-slotubo (copy of port/slotubo/absum.py; was a copy of port/gswl1/absum.py): console A/B summary of the GS chain bench runs (port/gpucut/gNN_X.gsw, X = B / A / K / T / G / L / C, sess_gpucut.sh).
Per launch the warm-pass means of wall / worker / GS thread / GS fence wait / GS busy (= GS minus wait) / GPU, hash_bad,
draws_pf; then per letter the mean of its launch means and the delta vs B, marked against the 0.4 ms/f threshold.
usage: python -I port/slotubo/absum.py g01_B g02_T g03_T g04_B ..."""
import os
import re
import statistics as st
import sys

H = os.path.dirname(os.path.abspath(__file__))
F = ('wall', 'worker', 'gs', 'gswait', 'gsbusy', 'gpu')
LINE = re.compile(r'\[gsw-rep\] (cold|warm) pass=(\d+) .*?wall_mspf=([\d.]+) worker_mspf=([\d.]+) gs_mspf=([\d.]+) '
                  r'gswait_mspf=([\d.]+) gpu_mspf=([\d.]+).*?draws_pf=([\d.]+).*?hash_checked=(\d+) hash_bad=(\d+)')
THRESHOLD = 0.4


def load(name):
    warm, bad, checked, draws = [], 0, 0, set()
    with open(os.path.join(H, name + '.gsw'), encoding='utf-8', errors='replace') as f:
        for ln in f:
            m = LINE.search(ln)
            if not m:
                continue
            wall, wk, gs, gw, gpu = (float(m.group(i)) for i in range(3, 8))
            bad += int(m.group(10))
            checked += int(m.group(9))
            draws.add(m.group(8))
            if m.group(1) == 'warm':
                warm.append((wall, wk, gs, gw, gs - gw, gpu))
    return warm, bad, checked, draws


def main():
    by = {}
    for name in sys.argv[1:]:
        warm, bad, checked, draws = load(name)
        if not warm:
            print('%s: no warm passes' % name)
            continue
        mean = [st.mean(v[i] for v in warm) for i in range(len(F))]
        rng = [max(v[i] for v in warm) - min(v[i] for v in warm) for i in range(len(F))]
        print('%s warm %d hash_checked %d hash_bad %d draws_pf %s | %s | range %s' % (
            name, len(warm), checked, bad, '/'.join(sorted(draws)), ' '.join('%s %.3f' % (F[i], mean[i]) for i in range(len(F))),
            ' '.join('%.2f' % r for r in rng)))
        by.setdefault(name.split('_')[-1], []).append(mean)
    if 'B' not in by:
        return
    base = [st.mean(c) for c in zip(*by['B'])]
    for k, runs in sorted(by.items()):
        m = [st.mean(c) for c in zip(*runs)]
        line = ' '.join('%s %.3f' % (F[i], m[i]) for i in range(len(F)))
        if k != 'B':
            line += ' | delta vs B ' + ' '.join('%s %+.3f%s' % (F[i], m[i] - base[i], '*' if abs(m[i] - base[i]) >= THRESHOLD else '')
                                                 for i in range(len(F)))
        print('%s (%d launches): %s' % (k, len(runs), line))
    print('(* = |delta| >= %.1f ms/f, the minimum credible difference)' % THRESHOLD)


if __name__ == '__main__':
    main()

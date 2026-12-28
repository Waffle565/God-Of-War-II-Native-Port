"""runedge2: copy of port/comb12/absum.py (port/runedge2/runs). comb12: copy of port/c11d/absum.py (port/comb12/runs). c11d: copy of port/comb11/absum.py (port/c11d/runs). perf-comb11: copy of port/cullsoa/absum.py reading port/comb11/runs/<run>.gsw. perf-cullsoa: copy of port/gswl1/absum.py + the worker on-core time (cpu_worker_mspf). perf-gswl1: console A/B summary of the GS chain bench runs (port/gswl1/gNN_X.gsw, X = B / T / S, sess_gswl1.sh).
Per launch the warm-pass means of wall / worker / GS thread / GS fence wait / GS busy (= GS minus wait) / GPU, hash_bad,
draws_pf; then per letter the mean of its launch means and the delta vs B, marked against the 0.4 ms/f threshold.
usage: python -I port/gswl1/absum.py g01_B g02_T g03_T g04_B ..."""
import os
import re
import statistics as st
import sys

H = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'runs')
F = ('wall', 'worker', 'wk_cpu', 'gs', 'gswait', 'gsbusy', 'gpu')
LINE = re.compile(r'\[gsw-rep\] (cold|warm) pass=(\d+) .*?wall_mspf=([\d.]+) worker_mspf=([\d.]+) gs_mspf=([\d.]+) '
                  r'gswait_mspf=([\d.]+) gpu_mspf=([\d.]+) cpu_worker_mspf=(-?[\d.]+).*?draws_pf=([\d.]+).*?hash_checked=(\d+) hash_bad=(\d+)')
THRESHOLD = 0.4


def load(name):
    warm, bad, checked, draws = [], 0, 0, set()
    with open(os.path.join(H, name + '.gsw'), encoding='utf-8', errors='replace') as f:
        for ln in f:
            m = LINE.search(ln)
            if not m:
                continue
            wall, wk, gs, gw, gpu, wc = (float(m.group(i)) for i in range(3, 9))
            bad += int(m.group(11))
            checked += int(m.group(10))
            draws.add(m.group(9))
            if m.group(1) == 'warm':
                warm.append((wall, wk, wc, gs, gw, gs - gw, gpu))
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

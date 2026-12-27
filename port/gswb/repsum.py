"""perf-gswb2: summarise the console replay runs (port/gswb/gNN_X.gsw): per run the warm means, then the spread across runs
and the fake-slowdown recovery against the base runs. usage: python -I port/gswb/repsum.py g05_R g06_R ... [--fake W:g10_W G:g11_G]"""
import os
import re
import statistics as st
import sys

H = os.path.dirname(os.path.abspath(__file__))
F = ('wall', 'worker', 'gs', 'gswait', 'gpu')
LINE = re.compile(r'\[gsw-rep\] (cold|warm) pass=(\d+) .*?wall_mspf=([\d.]+) worker_mspf=([\d.]+) gs_mspf=([\d.]+) '
                  r'gswait_mspf=([\d.]+) gpu_mspf=([\d.]+).*?draws_pf=([\d.]+).*?hash_checked=(\d+) hash_bad=(\d+)')


def load(name):
    passes = []
    with open(os.path.join(H, name + '.gsw'), encoding='utf-8', errors='replace') as f:
        for ln in f:
            m = LINE.search(ln)
            if m:
                passes.append(dict(kind=m.group(1), vals=[float(m.group(i)) for i in range(3, 8)], draws=float(m.group(8)),
                                   checked=int(m.group(9)), bad=int(m.group(10))))
    return passes


def warm_means(passes):
    warm = [p['vals'] for p in passes if p['kind'] == 'warm']
    return [st.mean(v[i] for v in warm) for i in range(len(F))] if warm else None


def main():
    args = sys.argv[1:]
    fakes = []
    if '--fake' in args:
        k = args.index('--fake')
        fakes = [a.split(':', 1) for a in args[k + 1:]]
        args = args[:k]
    base = {}
    for name in args:
        ps = load(name)
        wm = warm_means(ps)
        warm = [p['vals'] for p in ps if p['kind'] == 'warm']
        rng = [max(v[i] for v in warm) - min(v[i] for v in warm) for i in range(len(F))] if warm else []
        bad = sum(p['bad'] for p in ps)
        print('%s passes %d hash_bad %d warm mean %s range %s' % (
            name, len(ps), bad, ' '.join('%s %.3f' % (F[i], wm[i]) for i in range(len(F))) if wm else '-',
            ' '.join('%.3f' % r for r in rng)))
        if wm:
            base[name] = wm
    if base:
        cols = list(zip(*base.values()))
        print('across %d runs (warm means): %s' % (len(base), ' '.join(
            '%s %.3f..%.3f (range %.3f)' % (F[i], min(cols[i]), max(cols[i]), max(cols[i]) - min(cols[i])) for i in range(len(F)))))
    ref = [st.mean(c) for c in zip(*base.values())] if base else None
    for which, name in fakes:
        wm = warm_means(load(name))
        if not wm or not ref:
            print('%s: no warm passes' % name)
            continue
        print('%s (%s): delta vs base: %s' % (name, which, ' '.join('%s %+.3f' % (F[i], wm[i] - ref[i]) for i in range(len(F)))))


if __name__ == '__main__':
    main()

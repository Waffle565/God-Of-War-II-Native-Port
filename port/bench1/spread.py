"""perf-bench (2026-12-27): launch-to-launch spread of the repeatability bench (docs/performance.md "Repeatability
bench"). Per run: frame-weighted means over the windows t in (arrival + A, arrival + B] (warp arrival from the log;
default A=30, B=180), as port/cpu2ab/ab.py sums them: fps, min 5-s fps, GameThread, GS worker, worker per 1000 VU runs,
GS thread busy (fence wait), GPU, VU runs/f, draws/f. Then per metric: mean, SD, range (max - min) over the runs.
usage: python -I port/bench1/spread.py [-a A] [-b B] <run dir> <run dir> ..."""
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from series import windows  # noqa: E402

KEYS = ('fps', 'fmin', 'gt', 'wk', 'wkk', 'gs', 'wait', 'gpu', 'runs', 'draws')


def one(d, a, b):
    ws, arr = windows(d)
    if arr is None:
        return None
    sel = [w for w in ws if arr + a < w['t'] <= arr + b]
    f = sum(w['frames'] for w in sel)
    if not f:
        return None
    s = lambda k: sum(w[k] * w['frames'] for w in sel)  # noqa: E731  (ms/f x frames = ms)
    return dict(n=len(sel), fps=f / (5.0 * len(sel)), fmin=min(w['fps'] for w in sel), gt=s('gt') / f, wk=s('wk') / f,
                wkk=1000 * s('wk') / s('runs'), gs=s('gs') / f, wait=s('wait') / f, gpu=s('gpu') / f,
                runs=s('runs') / f, draws=s('draws') / f)


def main(argv):
    a, b = 30.0, 180.0
    while argv and argv[0] in ('-a', '-b'):
        if argv[0] == '-a': a = float(argv[1])
        else: b = float(argv[1])
        argv = argv[2:]
    rows = []
    for d in argv:
        r = one(d, a, b)
        print(f"{d}: {'no warp / no windows' if r is None else ''}")
        if r: rows.append(r)
    print(f'window (arrival + {a:.0f}, arrival + {b:.0f}]')
    print('| run | win | ' + ' | '.join(KEYS) + ' |')
    for d, r in zip(argv, rows):
        print(f"| {d.split('/')[-2] if '/' in d else d} | {r['n']} | " + ' | '.join(f'{r[k]:.2f}' for k in KEYS) + ' |')
    if len(rows) > 1:
        print('| mean | | ' + ' | '.join(f"{st.mean(r[k] for r in rows):.2f}" for k in KEYS) + ' |')
        print('| SD | | ' + ' | '.join(f"{st.stdev(r[k] for r in rows):.2f}" for k in KEYS) + ' |')
        print('| range | | ' + ' | '.join(f"{max(r[k] for r in rows) - min(r[k] for r in rows):.2f}" for k in KEYS) + ' |')


if __name__ == '__main__':
    main(sys.argv[1:])

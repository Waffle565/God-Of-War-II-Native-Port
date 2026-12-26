"""perf-bench (2026-12-27): per-5-s-window series of one run's log.txt (same sums as port/cpu2ab/ab.py's run()):
t, fps, GameThread, GS worker, VU runs/f, GS thread busy (fence wait), GPU, draws/f. Marks the warp arrival.
usage: python -I port/bench1/series.py <run dir> [t_lo t_hi]"""
import os
import re
import sys

TAGS = ('gs-hw-present', 'gsw-split', 'gs-gl', 'gs-dk-gpu')


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


def windows(d):
    cur, out, arr = {}, [], None
    for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        m = re.match(r'\[gow2-warp\] arrived \S+ at ([\d.]+)', ln)
        if m:
            arr = float(m.group(1))
        for tag in TAGS:
            if ln.startswith('[' + tag + ']'):
                cur[tag] = kv(ln)
        if ln.startswith('[gs-dk] draws='):
            cur['dk'] = kv(ln)
        if ln.startswith('[gow-perf]'):
            q = kv(ln)
            if all(k in cur for k in TAGS + ('dk',)):
                f = cur['gs-hw-present'].get('full', 0)
                if f:
                    out.append(dict(t=q.get('t', 0), fps=f / 5.0, gt=q.get('ee_ms', 0) / f,
                                    wk=cur['gsw-split']['job_ms'] / f, runs=cur['gsw-split']['runs'] / f,
                                    gs=cur['gs-gl']['busy_ms'] / f, wait=cur['dk']['wait_ms'] / f,
                                    gpu=cur['gs-dk-gpu']['busy_ms'] / f, draws=cur['dk']['draws'] / f, frames=f))
            cur = {}
    return out, arr


def main(argv):
    ws, arr = windows(argv[1])
    lo, hi = (float(argv[2]), float(argv[3])) if len(argv) > 3 else (-1, 1e9)
    print(f'warp arrival {arr}')
    print('t fps GT worker runs/f GS(wait) GPU draws/f')
    for w in ws:
        if lo < w['t'] <= hi:
            print(f"{w['t']:.0f} {w['fps']:.1f} {w['gt']:.2f} {w['wk']:.2f} {w['runs']:.0f} {w['gs']:.2f}({w['wait']:.2f}) "
                  f"{w['gpu']:.2f} {w['draws']:.0f}")


if __name__ == '__main__':
    main(sys.argv)

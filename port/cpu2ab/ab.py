"""sw-cpu2ab (2026-12-25): per-run loads and the A/B pair verdicts of docs/performance.md "Test protocol for console A/B".
Per run (5 s windows; fight t in (105, 330], Rhodes run3 t in (50, 140] = state 11 .. the first MPEG): fps mean, min 5 s,
GameThread ee_ms/f, GS worker job_ms/f and per 1000 VU runs, GS thread busy / fence wait / CPU per draw, GPU busy per
draw, runs/f, draws/f (content.py's sums, per [gs-hw-present] full frame).
Pairs: adjacent runs of the two arms in the manifest order (ABCCBA blocks). Primary metrics (B - A per pair, mean):
GameThread ms/f; worker per 1000 runs, GS thread CPU per draw, GPU per draw, each x the reference arm's mean runs/f /
draws/f (raw ms/f instead when runs/f or draws/f differ by > 6 % / 3 %). Parity: every primary <= +0.5 ms/f; grey zone
+0.25 .. +0.75 -> 4 more pairs; fps guard mean >= -3.0, min window >= -5.0.
usage: python -I port/cpu2ab/ab.py <manifest> [X-Y ...]   manifest lines: "<arm> <run dir>" in run order;
       X-Y = comparison X vs reference Y (default C-B B-A)"""
import os
import re
import statistics as st
import sys


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


TAGS = ('gs-hw-present', 'gsw-split', 'gs-gl', 'gs-dk-gpu')


def run(d):
    lo, hi = (50.0, 140.0) if os.path.basename(d.rstrip('/\\')).startswith('run3') else (105.0, 330.0)
    cur, s, fps = {}, dict(f=0, ee=0, job=0, runs=0, gs=0, wait=0, draws=0, gpu=0, n=0), []
    for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        for tag in TAGS:
            if ln.startswith('[' + tag + ']'):
                cur[tag] = kv(ln)
        if ln.startswith('[gs-dk] draws='):
            cur['dk'] = kv(ln)
        if ln.startswith('[gow-perf]'):
            q = kv(ln)
            if lo < q.get('t', 0) <= hi and all(k in cur for k in TAGS + ('dk',)):
                fr = cur['gs-hw-present'].get('full', 0)
                s['n'] += 1; s['f'] += fr; fps.append(fr / 5.0); s['ee'] += q.get('ee_ms', 0)
                s['job'] += cur['gsw-split']['job_ms']; s['runs'] += cur['gsw-split']['runs']
                s['gs'] += cur['gs-gl']['busy_ms']; s['wait'] += cur['dk']['wait_ms']
                s['draws'] += cur['dk']['draws']; s['gpu'] += cur['gs-dk-gpu']['busy_ms']
            cur = {}
    f = s['f']
    if not f:
        return None
    return dict(n=s['n'], fps=f / (5.0 * s['n']), fmin=min(fps), gt=s['ee'] / f, worker=s['job'] / f,
                wk_krun=1000 * s['job'] / s['runs'], gsbusy=s['gs'] / f, wait=s['wait'] / f, gscpu=(s['gs'] - s['wait']) / f,
                gs_us_draw=1000 * (s['gs'] - s['wait']) / s['draws'], gpu=s['gpu'] / f,
                gpu_us_draw=1000 * s['gpu'] / s['draws'], runs_f=s['runs'] / f, draws_f=s['draws'] / f)


def pairs(seq, x, y):
    out, used = [], set()
    for i in range(len(seq) - 1):
        a, b = seq[i], seq[i + 1]
        if i in used or i + 1 in used or {a[0], b[0]} != {x, y}:
            continue
        used |= {i, i + 1}
        out.append((a, b) if a[0] == x else (b, a))
    return out


def verdict(seq, x, y):
    ps = pairs(seq, x, y)
    if not ps:
        print(f'{x} vs {y}: no pairs'); return
    rx = [p[0][2] for p in ps]; ry = [p[1][2] for p in ps]
    mr = st.mean(r['runs_f'] for r in ry); md = st.mean(r['draws_f'] for r in ry)
    dr = st.mean(r['runs_f'] for r in rx) / mr - 1; dd = st.mean(r['draws_f'] for r in rx) / md - 1
    same_runs, same_draws = abs(dr) <= 0.06, abs(dd) <= 0.03
    prim = {
        'GameThread': [a['gt'] - b['gt'] for a, b in zip(rx, ry)],
        'worker': [(a['wk_krun'] - b['wk_krun']) * mr / 1000 if same_runs else a['worker'] - b['worker'] for a, b in zip(rx, ry)],
        'GS thread CPU': [(a['gs_us_draw'] - b['gs_us_draw']) * md / 1000 if same_draws else a['gscpu'] - b['gscpu'] for a, b in zip(rx, ry)],
        'GPU': [(a['gpu_us_draw'] - b['gpu_us_draw']) * md / 1000 if same_draws else a['gpu'] - b['gpu'] for a, b in zip(rx, ry)],
    }
    raw = {k: st.mean(a[k] - b[k] for a, b in zip(rx, ry)) for k in ('gt', 'worker', 'gsbusy', 'wait', 'gscpu', 'gpu')}
    dfps = [a['fps'] - b['fps'] for a, b in zip(rx, ry)]; dmin = [a['fmin'] - b['fmin'] for a, b in zip(rx, ry)]
    print(f"{x} vs {y}: {len(ps)} pairs ({', '.join(os.path.basename(os.path.dirname(a[1])) + '/' + os.path.basename(os.path.dirname(b[1])) for a, b in ps)})")
    print(f"  work: runs/f {dr * 100:+.1f} % ({'per-unit' if same_runs else 'RAW'}), draws/f {dd * 100:+.1f} % "
          f"({'per-unit' if same_draws else 'RAW'}); ref runs/f {mr:.1f} draws/f {md:.1f}")
    print('  raw ms/f diff: ' + ' '.join(f'{k} {v:+.2f}' for k, v in raw.items()))
    bad, grey = [], []
    for k, v in prim.items():
        m = st.mean(v); sd = st.stdev(v) if len(v) > 1 else 0.0
        print(f"  primary {k}: {m:+.3f} ms/f (pair SD {sd:.2f}; pairs {' '.join(f'{q:+.2f}' for q in v)})")
        if m > 0.5: bad.append(f'{k} {m:+.2f}')
        if 0.25 <= m <= 0.75: grey.append(k)
    gm, gn = st.mean(dfps), st.mean(dmin)
    guard = gm >= -3.0 and gn >= -5.0
    print(f"  fps diff mean {gm:+.2f} (pairs {' '.join(f'{q:+.1f}' for q in dfps)}), min-window diff {gn:+.2f}: guard {'ok' if guard else 'FAIL'}")
    v = 'FAIL (' + ', '.join(bad) + ')' if bad else 'PASS (parity)'
    print(f"  VERDICT {x} vs {y}: {v}; grey zone: {', '.join(grey) if grey else 'none'}"
          f"{' -> 4 more pairs' if grey and len(ps) < 8 else ''}{'' if guard else '; fps guard FAIL -> 4 more pairs'}")


def main(argv):
    seq = []
    for ln in open(argv[1], encoding='utf-8'):
        if ln.strip() and not ln.startswith('#'):
            arm, d = ln.split(None, 1); d = d.strip(); r = run(d)
            if r is None:
                print(f'{d}: no windows'); continue
            seq.append((arm, d, r))
    print('| run | arm | win | fps | min 5 s | GameThread | worker | wk/1000 runs | GS thread (wait) | GS us/draw | GPU | GPU us/draw | runs/f | draws/f |')
    print('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
    for arm, d, r in seq:
        print(f"| {os.path.basename(os.path.dirname(d))} | {arm} | {r['n']} | {r['fps']:.1f} | {r['fmin']:.1f} | {r['gt']:.2f} | "
              f"{r['worker']:.2f} | {r['wk_krun']:.2f} | {r['gsbusy']:.2f} ({r['wait']:.2f}) | {r['gs_us_draw']:.1f} | {r['gpu']:.2f} | "
              f"{r['gpu_us_draw']:.1f} | {r['runs_f']:.1f} | {r['draws_f']:.0f} |")
    for a in sorted({q[0] for q in seq}):
        rs = [q[2] for q in seq if q[0] == a]
        print(f"| mean {a} ({len(rs)}) | | | {st.mean(r['fps'] for r in rs):.1f} | {st.mean(r['fmin'] for r in rs):.1f} | "
              f"{st.mean(r['gt'] for r in rs):.2f} | {st.mean(r['worker'] for r in rs):.2f} | | "
              f"{st.mean(r['gsbusy'] for r in rs):.2f} ({st.mean(r['wait'] for r in rs):.2f}) | | {st.mean(r['gpu'] for r in rs):.2f} | | | |")
    for c in (argv[2:] or ['C-B', 'B-A']):
        x, y = c.split('-'); verdict(seq, x, y)


if __name__ == '__main__':
    main(sys.argv)

"""perf-cpu2s (2026-12-26): cross-check of ab.py for the fight group. ab.py's per-1000-runs normalisation over-corrects
(the worker has a fixed per-frame part: on f17's A/B runs worker ~= 5.01 + 5.73 ms per 1000 runs/f, so ms per run falls
as runs/f rise). This prints each run's residual against that pooled fit (A + B runs of f17.lst, flags off, the same
code), for the worker (vs runs/f) and the GS thread CPU (vs draws/f), plus GPU ms/f, and the mean residual per arm.
usage: python -I port/cpu2ab/ab_res.py <manifest> [<fit manifest, default port/cpu2ab/f17.lst>]"""
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ab  # noqa: E402


def load(path):
    rows = [ln.split() for ln in open(path) if ln.strip() and not ln.startswith('#')]
    return [(a, d, ab.run(d)) for a, d in rows]


def fit(xs, ys):
    mx, my = st.mean(xs), st.mean(ys)
    b = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / sum((x - mx) ** 2 for x in xs)
    return my - b * mx, b


def main():
    runs = load(sys.argv[1])
    ref = [r for a, _, r in load(sys.argv[2] if len(sys.argv) > 2 else 'port/cpu2ab/f17.lst') if a in 'AB' and r]
    aw, bw = fit([r['runs_f'] for r in ref], [r['worker'] for r in ref])
    ag, bg = fit([r['draws_f'] for r in ref], [r['gscpu'] for r in ref])
    print('fit: worker %.2f + %.2f ms per 1000 runs/f; GS CPU %.2f + %.2f us per draw/f' % (aw, 1000 * bw, ag, 1000 * bg))
    per = {}
    for a, d, r in runs:
        if not r:
            print(a, d, 'no windows'); continue
        wr, gr = r['worker'] - (aw + bw * r['runs_f']), r['gscpu'] - (ag + bg * r['draws_f'])
        per.setdefault(a, []).append((wr, gr, r['gpu'], r['fps'], r['fmin']))
        print('%s %s runs/f %.0f worker %.2f res %+.2f | GS CPU %.2f res %+.2f | GPU %.2f | fps %.1f min %.1f' % (
            a, os.path.basename(os.path.dirname(d.rstrip('/'))), r['runs_f'], r['worker'], wr, r['gscpu'], gr, r['gpu'], r['fps'], r['fmin']))
    for a, v in sorted(per.items()):
        print('mean %s (%d): worker res %+.2f GS CPU res %+.2f GPU %.2f fps %.1f min %.1f' % (
            a, len(v), *(st.mean(x[i] for x in v) for i in range(5))))


if __name__ == '__main__':
    main()

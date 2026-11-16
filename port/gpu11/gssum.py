"""gow2-gpu11: GS-thread summary of GoW II Switch logs (console_hw.sh Pb / 1b runs, GOW_PERF_DIAG=1).
Per log: the fight window (t in (lo, hi], default 105-330 s, from [gow-perf] t=) and gameplay (35-60 s): fps
([gs-hw-present] full / 5 s), GSThread busy ms/f ([gs-gl] busy_ms / frames), its draw / stream / clut parts
([gs-hw-cpu]), GSStage gs_ms / f ([gow-perf]), GSWorker job ms/f ([gsw-split]) and the raw-vertex counters ([gs-hw-raw]).
usage: python -I port/gpu11/gssum.py [--win=lo-hi] <log.txt[.gz]>..."""
import gzip
import re
import sys

args = sys.argv[1:]
lo, hi = 105.0, 330.0
if args and args[0].startswith('--win='):
    lo, hi = map(float, args.pop(0)[6:].split('-'))


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


for path in args:
    op = gzip.open if path.endswith('.gz') else open
    cur, wins = {}, []
    with op(path, 'rt', encoding='utf-8', errors='replace') as f:
        for l in f:
            for tag in ('gs-gl', 'gs-hw-present', 'gs-hw-cpu', 'gs-hw-raw', 'gsw-split'):
                if l.startswith('[' + tag + ']'):
                    cur[tag] = kv(l)
            if l.startswith('[gow-perf]'):
                p = kv(l)
                cur['perf'] = p
                wins.append((p.get('t', 0.0), cur))
                cur = {}

    def summ(a, b):
        sel = [w for t, w in wins if a < t <= b and 'gs-gl' in w and 'gs-hw-present' in w]
        fr = sum(w['gs-hw-present'].get('full', 0) for w in sel)
        if not sel or fr == 0:
            return None
        g = lambda tag, key: sum(w.get(tag, {}).get(key, 0.0) for w in sel)  # noqa: E731
        return dict(n=len(sel), fps=fr / (5.0 * len(sel)), gsthread=g('gs-gl', 'busy_ms') / fr,
                    draw=g('gs-hw-cpu', 'draw_ms') / fr, stream=g('gs-hw-cpu', 'stream_ms') / fr,
                    clut=g('gs-gl', 'clut') / fr if False else g('gs-hw-cpu', 'clut_ms') / fr,
                    stage=g('perf', 'gs_ms') / fr, worker=g('gsw-split', 'job_ms') / fr,
                    verts=g('gs-hw-cpu', 'vertices') / fr, rawgpu=g('gs-hw-raw', 'gpu_verts') / fr,
                    rawcpu=g('gs-hw-raw', 'cpu_verts') / fr)
    for name, (a, b) in (('fight', (lo, hi)), ('gameplay', (35.0, 60.0))):
        r = summ(a, b)
        if not r:
            print(f'{path}: {name}: no windows')
            continue
        print(f"{path}: {name} {r['n']}w fps {r['fps']:.1f} GSThread {r['gsthread']:.2f} ms/f (draw {r['draw']:.2f} stream "
              f"{r['stream']:.2f} clut {r['clut']:.2f}) GSStage {r['stage']:.2f} worker {r['worker']:.2f} | verts/f "
              f"{r['verts']:.0f} raw gpu {r['rawgpu']:.0f} cpu {r['rawcpu']:.0f}")

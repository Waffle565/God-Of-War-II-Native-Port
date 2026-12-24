"""sw-clk1: one markdown row per run dir (port/clk1/rNN_*/run*): fps mean, min 5 s window, GameThread / GS worker /
GS thread ms per frame (absum.py's sums), GPU busy ms per frame (gpusum.py's), and for Rhodes (run3) the gameplay /
cutscene split at 40 fps. usage: python -I port/clk1/tab.py [run dir glob, default port/clk1/r*/run*]"""
import glob
import os
import re
import sys


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


def row(d):
    cur, wins = {}, []
    for l in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        for tag in ('gs-gl', 'gs-hw-present', 'gsw-split', 'gs-dk-gpu'):
            if l.startswith('[' + tag + ']'):
                cur[tag] = kv(l)
        if l.startswith('[gs-dk] draws='):
            cur['dk'] = kv(l)
        if l.startswith('[gow-perf]'):
            q = kv(l); cur['perf'] = q; wins.append((q.get('t', 0.0), cur)); cur = {}
    sel = [w for t, w in wins if 105.0 < t <= 330.0 and 'gs-gl' in w and 'gs-hw-present' in w]
    fr = sum(w['gs-hw-present'].get('full', 0) for w in sel)
    if not fr:
        return None
    g = lambda tag, key: sum(w.get(tag, {}).get(key, 0.0) for w in sel) / fr  # noqa: E731
    gw = [w for t, w in wins if 105.0 < t <= 330.0 and 'dk' in w and 'gs-dk-gpu' in w]  # gpusum.py's windows
    pres = sum(w['dk'].get('presents', 0) for w in gw)
    gpu = sum(w['gs-dk-gpu'].get('busy_ms', 0.0) for w in gw) / pres if pres else 0.0
    fps = sorted(w['gs-hw-present'].get('full', 0) / 5.0 for w in sel)
    extra = ''
    if os.path.basename(d).startswith('run3'):
        hi = [f for f in fps if f >= 40.0]; lo = [f for f in fps if f < 40.0]
        extra = f' {sum(hi) / max(1, len(hi)):.1f} ({len(hi)}w) / {sum(lo) / max(1, len(lo)):.1f} ({len(lo)}w) |'
    return (f"| {os.path.basename(os.path.dirname(d))} | {fr / (5.0 * len(sel)):.1f} | {fps[0]:.1f} | {g('perf', 'ee_ms'):.2f} | "
            f"{g('gsw-split', 'job_ms'):.2f} | {g('gs-gl', 'busy_ms'):.2f} | {gpu:.2f} |{extra}")


for d in sorted(x for x in glob.glob(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), 'r*', 'run*')) if os.path.exists(os.path.join(x, 'log.txt'))):
    r = row(d)
    print(r if r else f'| {d}: no windows |')

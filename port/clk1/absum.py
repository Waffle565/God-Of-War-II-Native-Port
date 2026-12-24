"""sw-ab3 (copy of port/ab2/absum.py): fight-window summary of console runs, port/gpu11/gssum.py's windows (t in (105, 330], [gs-gl] + [gs-hw-present]
present) plus the GameThread (EE) busy time: fps, GameThread ee_ms / f and iop_ms / f ([gow-perf]), GS worker job ms / f
([gsw-split]), GS thread busy ms / f ([gs-gl]), GSStage gs_ms / f, and the ee-native check lines when present.
usage: python -I port/ab3/absum.py <run dir>..."""
import os
import re
import sys


def kv(line):
    return {k: float(v) for k, v in re.findall(r'(\w+)=([\d.]+)', line)}


for d in sys.argv[1:]:
    p = os.path.join(d, 'log.txt')
    if not os.path.exists(p):
        print(f'{d}: no log'); continue
    cur, wins, eechk = {}, [], {}
    for l in open(p, encoding='utf-8', errors='replace'):
        for tag in ('gs-gl', 'gs-hw-present', 'gsw-split'):
            if l.startswith('[' + tag + ']'):
                cur[tag] = kv(l)
        if l.startswith('[gow-perf]'):
            q = kv(l); cur['perf'] = q; wins.append((q.get('t', 0.0), cur)); cur = {}
        m = re.match(r'\[ee-native\] eenat (\S+) (0x[0-9a-fA-F]+) .*?mismatches=(\d+)', l)
        if m:
            eechk[(m.group(1), m.group(2))] = (l.strip(), int(m.group(3)))
    sel = [w for t, w in wins if 105.0 < t <= 330.0 and 'gs-gl' in w and 'gs-hw-present' in w]
    fr = sum(w['gs-hw-present'].get('full', 0) for w in sel)
    if not sel or not fr:
        print(f'{d}: no fight windows'); continue
    g = lambda tag, key: sum(w.get(tag, {}).get(key, 0.0) for w in sel) / fr  # noqa: E731
    print(f"{os.path.basename(d)}: {len(sel)}w fps {fr / (5.0 * len(sel)):.1f} GameThread(ee) {g('perf', 'ee_ms'):.2f} "
          f"iop {g('perf', 'iop_ms'):.2f} worker {g('gsw-split', 'job_ms'):.2f} GSThread {g('gs-gl', 'busy_ms'):.2f} "
          f"GSStage {g('perf', 'gs_ms'):.2f} ms/f")
    if eechk:
        bad = sum(1 for v in eechk.values() if v[1])
        print(f'  ee-native check: {len(eechk)} functions reported, {bad} with mismatches')
        for k, v in eechk.items():
            if v[1]:
                print('   ', v[0][:200])

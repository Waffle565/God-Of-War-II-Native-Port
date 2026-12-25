"""sw-cpu2ab (2026-12-25): long-run report from one run's log.txt (GOW_PWR_LOG=1 + GOW_PERF_DIAG=1).
fps per 5 s window = [gs-hw-present] full / 5 (as ab.py); temperatures / battery / charger from the [switch-power] lines.
Prints a table per bucket (default 5 min of game time) and the coordinator's stop limits (2026-12-25):
SoC or PCB > 48 C, battery > 38 C, a rise > 1 C per 10 min after the first 30 min (10-min maxima), fps < 25 for 60 s
(12 windows in a row, after SKIP s), charger not "enough".
usage: python longrun.py <run dir> [bucket s=300] [skip s=120]"""
import os
import re
import sys


def kv(ln):
    return {k: float(v) for k, v in re.findall(r'(\w+)=(-?[\d.]+)', ln)}


def parse(d):
    win, pwr, present = [], [], None
    for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
        if ln.startswith('[gs-hw-present]'):
            present = kv(ln).get('full')
        elif ln.startswith('[gow-perf]'):
            q = kv(ln)
            if present is not None:
                win.append((q.get('t', 0), present / 5.0))
            present = None
        elif ln.startswith('[switch-power] t='):
            m = re.search(r't=(\d+).*charger (\S+).*\| bat ([\d.]+) C .*soc ([\d.]+) C pcb ([\d.]+) C', ln)
            if m:
                pwr.append((float(m[1]), m[2], float(m[3]), float(m[4]), float(m[5])))
    return win, pwr


def main(argv):
    d = argv[1]; bucket = float(argv[2]) if len(argv) > 2 else 300; skip = float(argv[3]) if len(argv) > 3 else 120
    win, pwr = parse(d)
    if not win:
        print('no perf windows'); return 1
    if not pwr:
        print('NO [switch-power] LINES: this build has no power meter (temperature / battery / charger limits not checkable)')
    end = max(win[-1][0], pwr[-1][0] if pwr else 0)
    print(f'{d}: {len(win)} windows, {len(pwr)} power lines, game time {end:.0f} s')
    print('| t (min) | fps mean | fps min 5 s | SoC max C | PCB max C | battery max C | charger |')
    print('|---|---|---|---|---|---|---|')
    b = 0.0
    while b < end:
        w = [f for t, f in win if b < t <= b + bucket and t > skip]
        p = [x for x in pwr if b < x[0] <= b + bucket]
        if w or p:
            fm = f'{sum(w) / len(w):.1f}' if w else '-'
            fn = f'{min(w):.1f}' if w else '-'
            print(f'| {b / 60:.0f}-{(b + bucket) / 60:.0f} | {fm} | {fn} | {max((x[3] for x in p), default=0):.1f} | '
                  f'{max((x[4] for x in p), default=0):.1f} | {max((x[2] for x in p), default=0):.1f} | '
                  f'{",".join(sorted({x[1] for x in p}))} |')
        b += bucket
    fails = []
    hot = [x for x in pwr if x[3] > 48 or x[4] > 48]
    if hot: fails.append(f'SoC/PCB > 48 C at t={hot[0][0]:.0f} (soc {hot[0][3]} pcb {hot[0][4]})')
    bh = [x for x in pwr if x[2] > 38]
    if bh: fails.append(f'battery > 38 C at t={bh[0][0]:.0f} ({bh[0][2]})')
    ch = [x for x in pwr if x[1] != 'enough']
    if ch: fails.append(f'charger {ch[0][1]} at t={ch[0][0]:.0f} ({len(ch)} lines)')
    tens = {}
    for x in pwr:
        k = int(x[0] // 600)
        tens[k] = (max(tens.get(k, (0, 0))[0], x[3]), max(tens.get(k, (0, 0))[1], x[4]))
    for k in sorted(tens):
        if k >= 3 and k - 1 in tens and (k + 1) * 600 <= end + 1:
            ds, dp = tens[k][0] - tens[k - 1][0], tens[k][1] - tens[k - 1][1]
            if ds > 1 or dp > 1:
                fails.append(f'rise > 1 C in 10 min at {k * 10}-{k * 10 + 10} min (SoC {ds:+.1f}, PCB {dp:+.1f})')
    if not pwr:
        fails.append('temperatures / battery / charger not logged')
    run = 0
    for t, f in win:
        if t <= skip:
            continue
        run = run + 1 if f < 25 else 0
        if run == 12:
            fails.append(f'fps < 25 for 60 s ending t={t:.0f}'); break
    print('10-min maxima SoC / PCB: ' + ', '.join(f'{k * 10}: {v[0]:.1f} / {v[1]:.1f}' for k, v in sorted(tens.items())))
    print('LIMITS: ' + ('ok' if not fails else 'FAIL: ' + '; '.join(fails)))
    return 0 if not fails else 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

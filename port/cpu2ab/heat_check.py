"""sw-cpu2ab heat hour (2026-12-25): the coordinator's limits over all segments of one console_hw_heat.sh session so far
(the game's log.txt can only be read after the game closes, so the hour runs as segments: phases "1 1 1 1"; this runs
after each one). Segment dirs <R>/run1, run1_2, run1_3 ... in order, joined on one time line (each segment's times
shifted by the previous segments' last t + GAP s). Limits: SoC or PCB > 48 C, battery > 38 C, charger not "enough",
fps < 25 for 60 s (12 windows in a row, after the first SKIP s of each segment), and after 30 min a rise > 1 C between
consecutive 10-min maxima (SoC or PCB); a segment with no [switch-power] line fails (meter missing).
Prints one line per segment and LIMITS ok / FAIL. exit 0 ok, 2 fail. usage: python heat_check.py <session dir> [gap s=90] [skip s=150]"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from longrun import parse  # noqa: E402


def segs(r):
    ds = [d for d in os.listdir(r) if re.fullmatch(r'run1(_\d+)?', d) and os.path.isfile(os.path.join(r, d, 'log.txt'))]
    return [os.path.join(r, d) for d in sorted(ds, key=lambda d: int(d.split('_')[1]) if '_' in d else 1)]


def main(argv):
    r = argv[1]; gap = float(argv[2]) if len(argv) > 2 else 90; skip = float(argv[3]) if len(argv) > 3 else 150
    fails, allp, off = [], [], 0.0
    for d in segs(r):
        win, pwr = parse(d)
        if not pwr:
            fails.append(f'{os.path.basename(d)}: no [switch-power] lines (meter missing)')
        run = 0
        for t, f in win:
            if t <= skip:
                continue
            run = run + 1 if f < 25 else 0
            if run == 12:
                fails.append(f'{os.path.basename(d)}: fps < 25 for 60 s ending t={t:.0f}'); break
        fl = [f for t, f in win if t > skip]
        end = max([w[0] for w in win] + [p[0] for p in pwr] + [0])
        print(f'{os.path.basename(d)}: offset {off / 60:.1f} min, {end:.0f} s, fps mean {sum(fl) / max(len(fl), 1):.1f} min {min(fl, default=0):.1f}, '
              f'SoC max {max((p[3] for p in pwr), default=0):.1f} PCB max {max((p[4] for p in pwr), default=0):.1f} '
              f'bat max {max((p[2] for p in pwr), default=0):.1f} C, charger {",".join(sorted({p[1] for p in pwr})) or "-"}')
        allp += [(t + off, ch, b, s, pc) for t, ch, b, s, pc in pwr]
        off += end + gap
    hot = [x for x in allp if x[3] > 48 or x[4] > 48]
    if hot: fails.append(f'SoC/PCB > 48 C at {hot[0][0] / 60:.1f} min (soc {hot[0][3]} pcb {hot[0][4]})')
    bh = [x for x in allp if x[2] > 38]
    if bh: fails.append(f'battery > 38 C at {bh[0][0] / 60:.1f} min ({bh[0][2]})')
    ch = [x for x in allp if x[1] != 'enough']
    if ch: fails.append(f'charger "{ch[0][1]}" at {ch[0][0] / 60:.1f} min ({len(ch)} lines)')
    tens = {}
    for x in allp:
        k = int(x[0] // 600)
        a = tens.get(k, (0.0, 0.0))
        tens[k] = (max(a[0], x[3]), max(a[1], x[4]))
    for k in sorted(tens):
        if k >= 3 and k - 1 in tens:
            ds, dp = tens[k][0] - tens[k - 1][0], tens[k][1] - tens[k - 1][1]
            if ds > 1 or dp > 1:
                fails.append(f'rise > 1 C in 10 min at {k * 10}-{k * 10 + 10} min (SoC {ds:+.1f}, PCB {dp:+.1f})')
    print('10-min maxima SoC / PCB: ' + ', '.join(f'{k * 10}: {v[0]:.1f} / {v[1]:.1f}' for k, v in sorted(tens.items())))
    print('LIMITS: ' + ('ok' if not fails else 'FAIL: ' + '; '.join(fails)))
    return 0 if not fails else 2


if __name__ == '__main__':
    sys.exit(main(sys.argv))

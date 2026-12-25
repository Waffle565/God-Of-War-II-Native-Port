"""sw-cpu2ab heat hour: per-minute curve from a run's [switch-power] lines (max SoC / PCB / battery, charger, power,
clocks min over the minute, fps mean of the 5-s [gs-hw-present] windows). usage: python pwr_curve.py <run dir> [bucket s=60]"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from longrun import parse  # noqa: E402

d = sys.argv[1]; bk = float(sys.argv[2]) if len(sys.argv) > 2 else 60
win, _ = parse(d)
rows = []
for ln in open(os.path.join(d, 'log.txt'), encoding='utf-8', errors='replace'):
    m = re.search(r'^\[switch-power\] t=(\d+) .*charger (\S+).*= ([-\d.]+) W \| bat ([\d.]+) C .*soc ([\d.]+) C pcb ([\d.]+) C(?: tskin ([\d.]+) C)? \| clk cpu ([\d.]+) gpu ([\d.]+) emc ([\d.]+)', ln)
    if m:
        rows.append((float(m[1]), m[2], float(m[3]), float(m[4]), float(m[5]), float(m[6]), float(m[8]), float(m[9]), float(m[10]), float(m[7] or 0)))
print('| min | SoC max | PCB max | tskin max | bat max | charger | W min..max | cpu / gpu / emc min | fps |')
print('|---|---|---|---|---|---|---|---|---|')
b = 0.0
end = rows[-1][0] if rows else 0
while b < end:
    r = [x for x in rows if b < x[0] <= b + bk]
    w = [f for t, f in win if b < t <= b + bk]
    if r:
        print(f'| {b / 60:.0f}-{(b + bk) / 60:.0f} | {max(x[4] for x in r):.1f} | {max(x[5] for x in r):.1f} | {max(x[9] for x in r):.1f} | {max(x[3] for x in r):.1f} | '
              f'{",".join(sorted({x[1] for x in r}))} | {min(x[2] for x in r):.2f}..{max(x[2] for x in r):.2f} | '
              f'{min(x[6] for x in r):.0f} / {min(x[7] for x in r):.1f} / {min(x[8] for x in r):.0f} | {sum(w) / max(len(w), 1):.1f} |')
    b += bk

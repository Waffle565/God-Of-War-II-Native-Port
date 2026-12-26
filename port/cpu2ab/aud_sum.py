"""fair-series (2026-12-26): summary of one GoW II console run log for the audio-level session: warp lines, 989 ERROR
counts, IRX / native error-path totals (last smpd-loader line), audio-stats (missing / dropped, all windows), switch-power
temperature ranges and fps per minute ([switch-power] fps), shader-fallback / error lines. usage: python aud_sum.py <log.txt>"""
import re
import sys
from collections import Counter

lines = open(sys.argv[1], encoding='utf-8', errors='replace').read().splitlines()
pr = lambda *a: print(*a)
for l in lines:
    if l.startswith('[gow2-warp]') or l.startswith('[switch-therm]') or 'game state 9 -> 11' in l:
        pr(' ', l[:160])
e989 = Counter(l.strip() for l in lines if l.startswith('989 ERROR'))
pr('  989 ERROR:', dict(e989) or 'none')
ld = [l for l in lines if l.startswith('[smpd-loader]')]
if ld:
    m = re.search(r'IRX: (\d+) error reports (\d+) other; native error paths: (\d+) reports (\d+) other', ld[-1])
    pr('  smpd-loader last: IRX err %s other %s; native error paths %s reports %s other' % m.groups() if m else ld[-1][:200])
asx = [l for l in lines if l.startswith('[audio-stats]')]
miss = [int(re.search(r' missing=(\d+)', l).group(1)) for l in asx if ' missing=' in l]
drop = [int(re.search(r' dropped=(\d+)', l).group(1)) for l in asx if ' dropped=' in l]
pr(f'  audio-stats windows {len(asx)}: missing max {max(miss, default=-1)}, dropped max {max(drop, default=-1)}')
irx = [l for l in lines if re.search(r'IRX: [1-9]', l)]
pr('  IRX nonzero lines:', len(irx))
pw = [l for l in lines if l.startswith('[switch-power] t=')]
def rng(key):
    v = [float(m.group(1)) for l in pw for m in [re.search(key + r' ([\d.]+) C', l)] if m]
    return f'{min(v):.1f}-{max(v):.1f}' if v else '-'
pr(f'  temps: soc {rng("soc")} pcb {rng("pcb")} bat {rng("bat [0-9]+ % .*?bat")}')
fps, full = [], None  # gs-hw-present full= frames per 5-s window, stamped by the next [gow-perf] t= (as ab.py)
for l in lines:
    if l.startswith('[gs-hw-present]'):
        m = re.search(r'full=(\d+)', l); full = int(m.group(1)) if m else None
    elif l.startswith('[gow-perf]') and full is not None:
        fps.append((float(re.search(r't=([\d.]+)', l).group(1)), full / 5.0)); full = None
by = {}
for t, f in fps:
    by.setdefault(int(t // 60), []).append(f)
pr('  fps per minute (mean/min 5-s window):', ' '.join(f'{k}:{sum(v)/len(v):.1f}/{min(v):.1f}' for k, v in sorted(by.items())))
odd = Counter(re.sub(r'\d+', 'N', l)[:120] for l in lines if re.search(r'(?i)error|fail|abort|panic|assert|timeout|stall', l)
              and not l.startswith(('[cd-native]', '[audio-stats]', '[smpd', '[snd989-declines]', '989 ERROR', '[switch-log]')))
for k, v in odd.most_common(12):
    pr(f'  {v:4d} x {k}')

"""sw-clk1: per run, in absum.py's fight windows (t in (105, 330]): mean fps, the worst and the 2nd-worst 5 s window
(the log's finest fps resolution: [gs-hw-present] full per 5 s [gow-perf] window), the applied clock lines
([switch] mode ... clocks, re-applied), and the SD log writes ([switch-log]).
usage: python -I port/clk1/clksum.py <run dir>..."""
import os
import re
import sys

for d in sys.argv[1:]:
    p = os.path.join(d, 'log.txt')
    if not os.path.exists(p):
        print(f'{d}: no log'); continue
    full, fps, clk, logl = None, [], [], []
    for l in open(p, encoding='utf-8', errors='replace'):
        if l.startswith('[gs-hw-present]'):
            m = re.search(r'full=(\d+)', l); full = int(m.group(1)) if m else None
        elif l.startswith('[gow-perf]'):
            t = float(re.search(r't=([\d.]+)', l).group(1))
            if 105.0 < t <= 330.0 and full is not None:
                fps.append(full / 5.0)
            full = None
        elif l.startswith('[switch]') and ('clock' in l):
            clk.append(l.strip()[:200])
        elif l.startswith('[switch-log]'):
            logl.append(l.strip()[:160])
    s = sorted(fps)
    if s:
        print(f'{os.path.basename(d)}: {len(s)}w mean {sum(s) / len(s):.1f} min5s {s[0]:.1f} 2nd {s[1] if len(s) > 1 else s[0]:.1f}')
    if os.path.basename(d).startswith('run3') and s:
        # Rhodes Load (RHOD50): gameplay near the 60 cap, then the Zeus in-engine cutscene locked near 30: split at 40 fps
        hi = [f for f in fps if f >= 40.0]; lo = [f for f in fps if f < 40.0]
        print(f'   rhodes: gameplay {len(hi)}w mean {sum(hi) / max(1, len(hi)):.1f} | cutscene {len(lo)}w mean '
              f'{sum(lo) / max(1, len(lo)):.1f}')
    for c in clk[:6]:
        print('  ', c)
    if len(clk) > 6:
        print(f'   ... {len(clk)} clock lines')
    if logl:
        print('  ', logl[len(logl) // 2])

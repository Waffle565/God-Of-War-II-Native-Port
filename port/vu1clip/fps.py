# gow2-clip: fight fps from a console run1 log: [gs-dk] presents per 5 s window; the fight = the last FIGHT windows
# before the close (FSECS 150 s of pad input -> 30 windows), the last window left out. usage: fps.py <log> [windows]
import sys, re
lines = open(sys.argv[1], encoding='utf-8', errors='replace').read().splitlines()
n = int(sys.argv[2]) if len(sys.argv) > 2 else 30
p = [int(m.group(1)) / 5.0 for l in lines if l.startswith('[gs-dk] ') for m in [re.search(r'presents=(\d+)', l)] if m]
vu = [l for l in lines if l.startswith('[gsw-split]')]
f = p[-n - 1:-1]
print('windows %d, fight %d: avg %.1f fps (min %.1f, max %.1f)' % (len(p), len(f), sum(f) / len(f), min(f), max(f)))
def avg(key, rows):
    v = [float(re.search(key + r'=([\d.]+)', l).group(1)) for l in rows if re.search(key + r'=([\d.]+)', l)]
    return v
r = vu[-n - 1:-1]
vm, vf, rn = avg('vu_ms', r), avg('vif_ms', r), avg('runs', r)
if rn:
    print('vu %.2f us / run, vif %.2f us / run, %.0f runs / s' % (1000 * sum(vm) / sum(rn), 1000 * sum(vf) / sum(rn), sum(rn) / (5 * len(rn))))

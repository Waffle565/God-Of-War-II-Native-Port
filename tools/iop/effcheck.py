#!/usr/bin/env python3
"""native vs shadow (gow2-iopn15) side-effect counts of one PC pair run: catches double effects of native code that
the shadow cannot see (e.g. applyServed running an SMPD function both as predicted writes and in place).
- SIF DMAs by size (0x5c0 = SMPD's status block) counted up to the same RPC line in both LIBSD traces (85 % of the
  shorter run: the runs' ends are cut at different game moments and the DMAs come in bursts); flagged above 2 %.
- SignalSema per semaphore id ([iop-sema], PS2X_IOP_NATIVE_STATS=1) per 1000 RPC lines: flagged only when the native
  run signals more than the shadow run (+10 %): threads made native signal less through the kernel by design.
usage: effcheck.py <shadow run dir> <native run dir>"""
import re, sys, collections
def load(d):
    marks = []  # cumulative DMA counters at every 1000th rpc line
    rpc = 0; dma = collections.Counter()
    with open(d + '/libsd.trace', 'r', errors='replace') as f:
        for line in f:
            if line.startswith('rpc'):
                rpc += 1
                if rpc % 1000 == 0: marks.append(dma.copy())
            elif line.startswith('dma'):
                p = line.split(); dma[p[3] if len(p) > 3 else '?'] += 1
    sema = {}
    with open(d + '/run.log', 'r', errors='replace') as f:
        for line in f:
            if line.startswith('[iop-sema] signals'):
                sema = {int(a): int(b) for a, b in re.findall(r' (-?\d+):(\d+)', line.split(':', 1)[1])}
    return rpc, marks, sema
(ra, ma, sa), (rb, mb, sb) = load(sys.argv[1]), load(sys.argv[2])
bad = 0
k = max(int(0.85 * min(len(ma), len(mb))) - 1, 0)
da, db = (ma[k] if ma else collections.Counter()), (mb[k] if mb else collections.Counter())
print(f'rpc lines shadow {ra} native {rb}; DMAs compared up to rpc line {(k + 1) * 1000}')
for s in sorted(set(da) | set(db), key=lambda s: -(da[s] + db[s]))[:6]:
    flag = abs(da[s] - db[s]) > max(20, 0.02 * max(da[s], db[s]))
    bad += flag
    print(f'dma size {s}: shadow {da[s]} native {db[s]}{"  <-- DIFFERS" if flag else ""}')
if not sa or not sb:
    print('[iop-sema] missing in a run (PS2X_IOP_NATIVE_STATS=1?)')
for s in sorted(set(sa) | set(sb)):
    a, b = sa.get(s, 0), sb.get(s, 0)
    x, y = 1000.0 * a / max(ra, 1), 1000.0 * b / max(rb, 1)
    flag = y > 1.10 * x and b - a > 50
    bad += flag
    print(f'sema {s}: signals shadow {a} native {b} ({x:.1f} / {y:.1f} per 1000 rpc){"  <-- NATIVE SIGNALS MORE" if flag else ""}')
print('EFFECT CHECK', 'FAILED' if bad else 'ok')

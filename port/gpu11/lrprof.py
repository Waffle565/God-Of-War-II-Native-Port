"""gow2-gpu11: callers of a sampled leaf (GOW_PC_SAMPLE_LR=<lo>-<hi> runs): the "c 7f <lr> <ra> <n>" lines of one pcs
file in a time window, by the symbol of the link register (and of the first return address on the stack).
usage: lrprof.py <pcs.gz> <syms.gz (nm -C --defined-only -n)> <lo_ms> <hi_ms> [N=25]"""
import bisect
import collections
import gzip
import sys

pcs, sp, lo, hi = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
N = int(sys.argv[5]) if len(sys.argv) > 5 else 25
syms = []
for line in gzip.open(sp, 'rt', errors='replace'):
    q = line.rstrip('\n').split(' ', 2)
    if len(q) == 3 and q[1] in 'tTwW':
        syms.append((int(q[0], 16), q[2]))
syms.sort()
addrs = [a for a, _ in syms]


def name(a):
    i = bisect.bisect_right(addrs, a) - 1
    return syms[i][1][:110] if i >= 0 else '?'


lrs, pairs, block, tot = collections.Counter(), collections.Counter(), [], 0
for line in gzip.open(pcs, 'rt'):
    p = line.split()
    if not p:
        continue
    if p[0] == 'w':  # the 5 s block just written ends at this time
        if lo <= int(p[1]) <= hi:
            for lr, ra, n in block:
                lrs[name(lr)] += n
                pairs[(name(lr), name(ra))] += n
                tot += n
        block = []
    elif p[0] == 'c' and p[1] == '7f':
        block.append((int(p[2], 16), int(p[3], 16), int(p[4])))
print('samples', tot)
for k, v in lrs.most_common(N):
    print('%6d %5.1f%% %s' % (v, 100.0 * v / max(tot, 1), k))
print('-- lr <- caller')
for (a, b), v in pairs.most_common(N):
    print('%6d %5.1f%% %s  <-  %s' % (v, 100.0 * v / max(tot, 1), a[:60], b[:60]))

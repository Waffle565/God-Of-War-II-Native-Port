"""gpu-sh6: leaf callers ('c <x> <lr> <ra> n' lines of a pcs file, GOW_PC_SAMPLE_LR) by the LR's function, from window N.
usage: python -I lrsym.py <pcs.gz> <syms.gz> [first window] [top]"""
import bisect, gzip, re, sys, collections
S = []
for l in gzip.open(sys.argv[2], 'rt', errors='replace'):
    m = re.match(r'([0-9a-f]+) [tTwW] (.*)', l)
    if m: S.append((int(m.group(1), 16), m.group(2).strip()))
S.sort(); A = [a for a, _ in S]
nm = lambda a: S[bisect.bisect_right(A, a) - 1][1][:100]
first = int(sys.argv[3]) if len(sys.argv) > 3 else 0
c = collections.Counter(); win = -1; tot = 0
for l in gzip.open(sys.argv[1], 'rt'):
    p = l.split()
    if p and p[0] == 'w': win += 1
    if win < first or not p or p[0] != 'c': continue
    n = int(p[4]) if len(p) > 4 else 1; tot += n
    c[nm(int(p[2], 16))] += n
for k, n in c.most_common(int(sys.argv[4]) if len(sys.argv) > 4 else 15): print(f"{100*n/tot:5.1f} % {k}")
print('total', tot)

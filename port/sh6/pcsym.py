"""gpu-sh6: top functions of a console sampler file (pcs_<thread>.txt.gz: 'addr count' lines, offsets from the main
image) against an nm -C -n listing (syms_<update>.txt.gz). usage: python -I pcsym.py <pcs.gz> <syms.gz> [top] [first window (w lines, 0-based; fight: 19)]"""
import bisect, gzip, re, sys, collections
S = []
for l in gzip.open(sys.argv[2], 'rt', errors='replace'):
    m = re.match(r'([0-9a-f]+) [tTwW] (.*)', l)
    if m: S.append((int(m.group(1), 16), m.group(2).strip()))
S.sort(); A = [a for a, _ in S]
c = collections.Counter(); tot = 0; win = -1; first = int(sys.argv[4]) if len(sys.argv) > 4 else 0
for l in gzip.open(sys.argv[1], 'rt'):
    p = l.split()
    if p and p[0] == 'w': win += 1
    if len(p) != 2 or win < first: continue
    a, n = int(p[0], 16), int(p[1]); tot += n
    i = bisect.bisect_right(A, a) - 1
    c[S[i][1][:110] if i >= 0 else '?'] += n
for k, n in c.most_common(int(sys.argv[3]) if len(sys.argv) > 3 else 30):
    print(f"{100*n/tot:5.1f} % {k}")
print('total', tot)

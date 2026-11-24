"""gow2-cmp3: align the two tee renderers' [tee-trace] draw streams per present (a mesh batch may be drawn as more
draws than the CPU copy) and print the first draw after which the stream of target hashes (fbp, col, dep) no longer
matches. usage: python port/cmp3/align.py <run.log> [present ...]"""
import re, sys, collections
rx = re.compile(r'^\[tee-trace\] r=([ms]) p=(\d+) n=(\d+) fbp=(\d+) zbp=(\d+) mesh=(\d) tris=(\d+) (.*) col=(\w+) dep=(\w+)')
D = collections.defaultdict(lambda: {'m': [], 's': []})
for line in open(sys.argv[1], errors='replace'):
    m = rx.match(line)
    if m:
        r, p, n, fbp, zbp, mesh, tris, rest, col, dep = m.groups()
        D[int(p)][r].append((int(n), int(fbp), col, dep, mesh, tris, rest))
want = [int(x) for x in sys.argv[2:]] or sorted(D)
for p in want:
    M, S = D[p]['m'], D[p]['s']
    # the hash state after each draw: per target the last (col, dep); compare the sequence of distinct states
    def states(L):
        out = []
        for d in L:
            k = (d[1], d[2], d[3])
            if not out or out[-1][0] != k:
                out.append((k, d))
        return out
    sm, ss = states(M), states(S)
    i = j = 0
    bad = None
    while i < len(sm) and j < len(ss):
        if sm[i][0] == ss[j][0]:
            i += 1; j += 1; continue
        # a split draw in one renderer: skip intermediate states of the same target in either stream
        mi = next((k for k in range(i, min(i + 4, len(sm))) if sm[k][0] == ss[j][0]), None)
        sj = next((k for k in range(j, min(j + 4, len(ss))) if ss[k][0] == sm[i][0]), None)
        if mi is not None:
            i = mi; continue
        if sj is not None:
            j = sj; continue
        bad = (sm[i][1], ss[j][1]); break
    print('p=%d draws m %d s %d: %s' % (p, len(M), len(S), 'aligned to the end' if bad is None else 'first mismatch'))
    if bad:
        for r, d in zip('ms', bad):
            print('   %s n=%d fbp=%d mesh=%s tris=%s %s col=%s dep=%s' % (r, d[0], d[1], d[4], d[5], d[6][:150], d[2], d[3]))

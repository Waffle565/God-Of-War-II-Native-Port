"""gow2-gpu13: GOW_GPU_MESH_TEE_TRACE log comparison: the mesh renderer's (r=m) and the shadow's (r=s) batch draws of the
traced present, in order; prints the first draws where the state or the target hashes differ (with a few around them).
usage: python -I port/gpu13/tracecmp.py <run.log> [context]"""
import re, sys

ctx = int(sys.argv[2]) if len(sys.argv) > 2 else 3
L = {'m': [], 's': []}
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-trace\] r=(\w) p=\d+ n=(\d+) (.*) col=(\w+) dep=(\w+)', line)
    if m:
        L[m.group(1)].append((m.group(3), m.group(4), m.group(5)))
a, b = L['m'], L['s']
print('draws: mesh renderer %d, shadow %d' % (len(a), len(b)))
strip = lambda k: re.sub(r' mesh=\d tris=\d+', '', k)
for i in range(min(len(a), len(b))):
    sa, sb = strip(a[i][0]), strip(b[i][0])
    if sa != sb or a[i][1:] != b[i][1:]:
        what = 'state' if sa != sb else ('colour' if a[i][1] != b[i][1] else '') + (' depth' if a[i][2] != b[i][2] else '')
        print('first difference at draw %d (%s)' % (i, what))
        for j in range(max(0, i - ctx), min(len(a), len(b), i + ctx + 1)):
            print('%s %5d m: %s col %s dep %s' % ('>' if j == i else ' ', j, a[j][0], a[j][1][:8], a[j][2][:8]))
            print('%s %5d s: %s col %s dep %s' % ('>' if j == i else ' ', j, b[j][0], b[j][1][:8], b[j][2][:8]))
        break
else:
    print('no difference in %d draws' % min(len(a), len(b)))

"""gow2-gpu16: GOW_GPU_MESH_TEE_TRACE(_TO) log comparison per present (lines with p=<present>): for each traced present the
first draw where the mesh renderer (r=m) and the shadow (r=s) differ in state or target hashes.
usage: python -I port/gpu16/tracecmp.py <run.log> [context] [present]"""
import re, sys

ctx = int(sys.argv[2]) if len(sys.argv) > 2 else 2
only = int(sys.argv[3]) if len(sys.argv) > 3 else None
P = {}
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-trace\] r=(\w) p=(\d+) n=(\d+) (.*) col=(\w+) dep=(\w+)', line)
    if m:
        P.setdefault(int(m.group(2)), {'m': [], 's': []})[m.group(1)].append((m.group(4), m.group(5), m.group(6)))
strip = lambda k: re.sub(r' vtx=\w+', '', re.sub(r' mesh=\d tris=\d+', '', k))
vtx = lambda k: (re.findall(r'vtx=(\w+)', k) or [''])[0]
for p in sorted(P):
    if only is not None and p != only:
        continue
    a, b = P[p]['m'], P[p]['s']
    for i in range(min(len(a), len(b))):
        sa, sb = strip(a[i][0]), strip(b[i][0])
        dv = vtx(a[i][0]) != vtx(b[i][0]) and ' mesh=1' not in a[i][0] and ' mesh=1' not in b[i][0]
        if sa != sb or a[i][1:] != b[i][1:] or dv:
            what = 'state' if sa != sb else ('vertices ' if dv else '') + ('colour' if a[i][1] != b[i][1] else '') + (' depth' if a[i][2] != b[i][2] else '')
            print('p %d: draws %d / %d, first difference at draw %d (%s)' % (p, len(a), len(b), i, what))
            if only is not None or ctx > 0:
                for j in range(max(0, i - ctx), min(len(a), len(b), i + ctx + 1)):
                    print('%s %5d m: %s col %s dep %s' % ('>' if j == i else ' ', j, a[j][0], a[j][1][:8], a[j][2][:8]))
                    print('%s %5d s: %s col %s dep %s' % ('>' if j == i else ' ', j, b[j][0], b[j][1][:8], b[j][2][:8]))
            break
    else:
        print('p %d: draws %d / %d, no difference' % (p, len(a), len(b)))

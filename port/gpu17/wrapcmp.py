"""gpu-tee2: GOW_GPU_MESH_TEE_WRAPTRACE log comparison: the counting batches ([tee-trace] lines) of the mesh renderer (r=m)
and the shadow (r=s) in order; prints the first ones whose state, pre or post hashes differ, with their [tee-wrap] lines.
usage: python -I port/gpu17/wrapcmp.py <run.log> [context]"""
import re, sys

ctx = int(sys.argv[2]) if len(sys.argv) > 2 else 2
L = {'m': [], 's': []}
W = {'m': [], 's': []}
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-wrap\] r=(\w) (.*)', line)
    if m:
        W[m.group(1)].append(m.group(2).strip())
        continue
    m = re.match(r'\[tee-trace\] r=(\w) p=(\d+) n=\d+ (.*) vtx=\w+ pre=(\w+) afail=\d+ col=(\w+) dep=(\w+)', line)
    if m:
        L[m.group(1)].append((m.group(2), re.sub(r' mesh=\d tris=\d+', '', m.group(3)), m.group(4), m.group(5), m.group(6)))
a, b = L['m'], L['s']
print('traced: mesh renderer %d, shadow %d' % (len(a), len(b)))
for i in range(min(len(a), len(b))):
    if a[i][1:] != b[i][1:]:
        print('first difference at %d' % i)
        for j in range(max(0, i - ctx), min(len(a), len(b), i + ctx + 1)):
            for r, x in (('m', a), ('s', b)):
                print('%s %4d %s p=%s %s pre %s col %s dep %s' % ('>' if j == i else ' ', j, r, x[j][0], x[j][1], x[j][2][:8], x[j][3][:8], x[j][4][:8]))
                if j < len(W[r]):
                    print('        %s' % W[r][j])
        break
else:
    print('no difference')

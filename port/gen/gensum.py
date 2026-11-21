#!/usr/bin/env python3
# gpu-gen (gow2-gen): summary of [vu1-gen] lines (GOW_VU1PKT_KINDTIME=1): gensum.py <run.log> [first last] (10 s lines)
# per K:loopKind tags / vertices / clip-path tags / strip-clip tags per 10 s
import re, sys
L = [l for l in open(sys.argv[1], errors='replace') if l.startswith('[vu1-gen]')]
a, b = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (0, len(L))
S = {}
for l in L[a:b]:
    for k, g, t, v, u, s in re.findall(r' K(\d+):(\d+) (\d+) (\d+) (\d+) (\d+);', l):
        x = S.setdefault((int(k), int(g)), [0, 0, 0, 0])
        for i, y in enumerate((t, v, u, s)):
            x[i] += int(y)
n = max(1, b - a)
print('lines %d..%d (%d)' % (a, b, len(L)))
for (k, g), x in sorted(S.items(), key=lambda z: -z[1][1]):
    print('K%-3d loop %-3d tags/10s %8.0f verts/10s %9.0f  clip %7.0f  strip %7.0f  verts/tag %.1f' % (
        k, g, x[0] / n, x[1] / n, x[2] / n, x[3] / n, x[1] / max(1, x[0])))

#!/usr/bin/env python3
# gow2-gpu10: summary of [vu1-kind] lines (GOW_VU1PKT_KINDTIME=1): kindsum.py <run.log> [first last] (line indexes, 10 s each)
import re, sys
L = [l for l in open(sys.argv[1], errors='replace') if l.startswith('[vu1-kind]')]
a, b = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (max(0, len(L) - 10), len(L))
S = {}
tot = totv = 0.0
for l in L[a:b]:
    m = re.match(r'\[vu1-kind\] 10s run ms ([\d.]+) vif ms ([\d.]+)', l)
    tot += float(m.group(1)); totv += float(m.group(2))
    for k, r, t, v, kb, cl, kn in re.findall(r' k(\d+) runs (\d+) run ([\d.]+) vif ([\d.]+) kick ([\d.]+)MB(?: cls ([\d.]+) kind ([\d.]+))?;', l):
        s = S.setdefault(int(k), [0, 0.0, 0.0, 0.0, 0.0, 0.0])
        s[0] += int(r); s[1] += float(t); s[2] += float(v); s[3] += float(kb); s[4] += float(cl or 0); s[5] += float(kn or 0)
n = b - a
print('lines %d..%d: per 10 s run %.1f ms vif %.1f ms' % (a, b, tot / n, totv / n))
for k, s in sorted(S.items(), key=lambda x: -(x[1][1] + x[1][2])):
    r = 1e3 / max(1, s[0])
    print('k%-3d runs/10s %7d  run %6.1f ms  vif %5.1f ms  (%4.1f %%)  us/run %5.2f + %4.2f (classify %.2f kind %.2f rest %.2f)  kick %6.1f MB' % (
        k, s[0] / n, s[1] / n, s[2] / n, 100 * (s[1] + s[2]) / (tot + totv), s[1] * r, s[2] * r, s[4] * r, s[5] * r, (s[1] - s[4] - s[5]) * r, s[3] / n))

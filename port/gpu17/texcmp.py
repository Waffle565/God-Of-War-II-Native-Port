"""gpu-tee2: [tee-tex] + [tee-trace] comparison by order (vtx ignored): the first traced draws whose texture memory /
palette hash, pre, colour or depth hash differ between the mesh renderer (r=m) and the shadow (r=s).
usage: python -I port/gpu17/texcmp.py <run.log> [count]"""
import re, sys

cnt = int(sys.argv[2]) if len(sys.argv) > 2 else 5
T = {'m': [], 's': []}
D = {'m': [], 's': []}
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-tex\] r=(\w) p=(\d+) n=(\d+) texh=(\w+) pal=(\w+)', line)
    if m:
        T[m.group(1)].append((m.group(2), m.group(3), m.group(4), m.group(5)))
        continue
    m = re.match(r'\[tee-trace\] r=(\w) p=(\d+) n=(\d+) (.*) vtx=\w+ pre=(\w+) afail=\d+ col=(\w+) dep=(\w+)', line)
    if m:
        D[m.group(1)].append((m.group(2), m.group(3), re.sub(r' mesh=\d tris=\d+', '', m.group(4)), m.group(5), m.group(6), m.group(7)))
print('traced: m %d / %d, s %d / %d' % (len(T['m']), len(D['m']), len(T['s']), len(D['s'])))
shown = 0
for i in range(min(len(D['m']), len(D['s']), len(T['m']), len(T['s']))):
    tm, ts, dm, ds = T['m'][i], T['s'][i], D['m'][i], D['s'][i]
    what = []
    if tm[2] != ts[2]: what.append('tex')
    if tm[3] != ts[3]: what.append('pal')
    if dm[2] != ds[2]: what.append('state')
    if dm[3] != ds[3]: what.append('pre')
    if dm[4] != ds[4]: what.append('col')
    if dm[5] != ds[5]: what.append('dep')
    if what:
        print('%5d p=%s n=%s %s | %s | m tex %s pal %s col %s | s tex %s pal %s col %s' % (i, dm[0], dm[1], ','.join(what), dm[2][:110],
              tm[2][:8], tm[3][:8], dm[4][:8], ts[2][:8], ts[3][:8], ds[4][:8]))
        shown += 1
        if shown >= cnt:
            break

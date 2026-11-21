#!/usr/bin/env python3
# gpu-int: totals of the check lines in a run.log (VCHK / VCHK=3 / SETCHK / CHECK / KEYCHK / VSTATE / FAMCHK)
import re, sys, collections
L = open(sys.argv[1], errors='replace').read().splitlines()
tot = collections.Counter(); other = collections.Counter(); ex = {}
for l in L:
    m = re.match(r'\[gs-hw-vchk\] batches (\d+) verts (\d+) bad verts (\d+)', l)
    if m: tot['vchk batches'] += int(m[1]); tot['vchk verts'] += int(m[2]); tot['vchk bad'] += int(m[3]); t = re.search(r'bad triangle lists (\d+)', l); tot['vchk bad tri lists'] += int(t[1]) if t else 0; continue
    m = re.match(r'\[gs-hw-vchk\] gl \(real compile\) verts (\d+) bad (\d+)', l)
    if m: tot['gl verts'] += int(m[1]); tot['gl bad'] += int(m[2]); continue
    m = re.match(r'\[(gpu-mesh[a-z0-9-]*keychk)\] hits (\d+) differing (\d+)', l)
    if m: tot[m[1] + ' hits'] += int(m[2]); tot[m[1] + ' diff'] += int(m[3]); continue
    m = re.match(r'\[([a-z0-9-]+)\]', l)
    if m and re.search(r'chk|check|vstate|famchk|tee', m[1]):
        k = m[1] + ' ' + ' '.join(re.sub(r'[0-9a-fx.]+', '#', l[len(m[0]):]).split()[:3])
        other[k] += 1; ex.setdefault(k, l[:230])
for k, v in tot.items(): print('%-40s %d' % (k, v))
for k, v in other.most_common(40): print('%6d  %s' % (v, ex[k]))
# per-10 s CHECK counters: "check [runs R] verts V bad B" / "check N bad B" summed per tag (gen: per family)
C = collections.OrderedDict()
for l in L:
    m = re.match(r'\[([a-z0-9-]+)\]( fam (\d+))?', l)
    c = re.search(r'\| check (?:runs (\d+) )?(?:verts )?(\d+) bad (\d+)', l)
    if m and c:
        k = m[1] + (' fam ' + m[3] if m[3] else '')
        x = C.setdefault(k, [0, 0, 0, 0]); x[0] += 1; x[1] += int(c[1] or 0); x[2] += int(c[2]); x[3] += int(c[3])
for k, x in C.items(): print('CHECK %-26s lines %3d runs %9d verts/elems %10d bad %d' % (k, *x))

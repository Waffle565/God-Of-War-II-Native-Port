"""gow2-cmp3: classify the [tee-hash] first mismatches of a run: the mismatching m / s draws' kind, and whether the m
draw is one of a split (the next m draw has the same state). usage: python port/cmp3/hashcls.py <run.log>"""
import re, sys, collections
blocks, cur = [], None
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-hash\] p=(\d+) draws m (\d+) s (\d+): first mismatch m (\d+) s (\d+)', line)
    if m:
        cur = {'p': int(m[1]), 'i': int(m[4]), 'j': int(m[5]), 'm': {}, 's': {}}; blocks.append(cur); continue
    m = re.match(r'\[tee-hash\]  ([ms]) n=(\d+) (.*)', line)
    if m and cur:
        f = dict(kv.split('=', 1) for kv in m[3].split() if '=' in kv)
        cur[m[1]][int(m[2])] = (f, m[3])
cls = collections.Counter()
for b in blocks:
    if b['i'] == 0 and b['j'] == 0:
        cls['carried (mismatch at draw 0)'] += 1; continue
    M, S = b['m'].get(b['i']), b['s'].get(b['j'])
    if not M or not S:
        cls['?'] += 1; continue
    key = lambda f: (f[0]['fbp'], f[0]['test'], f[0]['alpha'], f[0]['tex0'])
    Mn = b['m'].get(b['i'] + 1)
    split = Mn is not None and key(Mn) == key(M) and M[0]['mesh'] == '1'
    c = 'm mesh=%s fam=%s test=%s split=%d | s mesh=%s' % (M[0]['mesh'], M[0]['fam'], M[0]['test'], split, S[0]['mesh'])
    cls[c] += 1
    if not split and cls[c] <= 2:
        print('p=%d' % b['p']); print('  m', M[1][:200]); print('  s', S[1][:200])
for k, v in cls.most_common():
    print('%5d %s' % (v, k))
# origins: mismatches whose previous present matched
bad = {b['p'] for b in blocks}
print('--- origins (previous present clean) ---')
oc = collections.Counter()
for b in blocks:
    if b['p'] - 1 in bad:
        continue
    M, S = b['m'].get(b['i']), b['s'].get(b['j'])
    if not M or not S:
        oc['?'] += 1; continue
    key = lambda f: (f[0]['fbp'], f[0]['test'], f[0]['alpha'], f[0]['tex0'])
    Mn = b['m'].get(b['i'] + 1)
    split = Mn is not None and key(Mn) == key(M) and M[0]['mesh'] == '1'
    c = 'm mesh=%s fam=%s test=%s split=%d | s mesh=%s' % (M[0]['mesh'], M[0]['fam'], M[0]['test'], split, S[0]['mesh'])
    oc[c] += 1
    print('p=%d i=%d j=%d %s' % (b['p'], b['i'], b['j'], c))
for k, v in oc.most_common():
    print('%5d %s' % (v, k))

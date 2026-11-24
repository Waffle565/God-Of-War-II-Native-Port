"""gow2-cmp4: for each [tee-hash] first mismatch: does depth differ after the draw (pass draw) or only colour (fail draw)?
usage: python port/cmp3/hashdep.py <run.log>"""
import re, sys, collections
blocks, cur = [], None
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'\[tee-hash\] p=(\d+) draws m (\d+) s (\d+): first mismatch m (\d+) s (\d+)', line)
    if m:
        cur = {'p': int(m[1]), 'i': int(m[4]), 'j': int(m[5]), 'm': {}, 's': {}}; blocks.append(cur); continue
    m = re.match(r'\[tee-hash\]  ([ms]) n=(\d+) (.*)', line)
    if m and cur:
        cur[m[1]][int(m[2])] = dict(kv.split('=', 1) for kv in m[3].split() if '=' in kv)
c = collections.Counter()
for b in blocks:
    M, S = b['m'].get(b['i']), b['s'].get(b['j'])
    if not M or not S: continue
    d = lambda f: '?' if f not in M else 'diff' if M[f] != S[f] else 'same'
    k = 'fam=%s test=%s mesh=%s dep %s col %s rgb %s tex %s pal %s' % (M['fam'], M['test'], M['mesh'], d('dep'), d('col'), d('rgb'), d('tx'), d('pl')) + ' vin %s' % d('vin')
    c[k] += 1
for k, v in c.most_common(): print('%5d %s' % (v, k))

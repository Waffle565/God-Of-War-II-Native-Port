"""gow2-cmp4: at each [tee-hash] first mismatch with differing input hashes (vin=): does the other renderer's next draw
continue the same state, and do the input counts add up (m = s[j] + s[j+1], or s = m[i] + m[i+1])?
usage: python port/cmp3/vinsplit.py <run.log>"""
import re, sys, collections
L = open(sys.argv[1], errors='replace').read().split('\n')
c = collections.Counter(); ex = []
def rec(x):
    f = dict(kv.split('=', 1) for kv in x.split() if '=' in kv)
    n = re.search(r'vin=\w+/(\d+)', x)
    f['N'] = int(n[1]) if n else -1
    return f
for k, l in enumerate(L):
    m = re.match(r'\[tee-hash\] p=(\d+) draws m (\d+) s (\d+): first mismatch m (\d+) s (\d+)', l)
    if not m: continue
    i, j = int(m[4]), int(m[5]); M = {}; S = {}
    for x in L[k + 1:k + 9]:
        mm = re.match(r'\[tee-hash\]  ([ms]) n=(\d+) (.*)', x)
        if mm: (M if mm[1] == 'm' else S)[int(mm[2])] = rec(mm[3])
    if i not in M or j not in S or M[i].get('vin') == S[j].get('vin'): continue
    key = lambda f: (f['tex0'], f['test'], f['alpha'], f['fbp'])
    a, b = M[i]['N'], S[j]['N']
    t = 'm>s' if a > b else 'm<s' if a < b else 'm=s'
    nxt = S.get(j + 1) if a > b else M.get(i + 1) if a < b else None
    same = nxt is not None and key(nxt) == key(S[j])
    add = nxt is not None and ((a > b and b + nxt['N'] == a) or (a < b and a + nxt['N'] == b))
    c['%s next-same-state=%d adds-up=%d' % (t, same, add)] += 1
    if len(ex) < 3 and not add: ex.append((m[1], i, j, a, b, nxt and nxt['N'], nxt and key(nxt), key(S[j])))
for k, v in c.most_common(): print('%5d %s' % (v, k))
for e in ex: print(e)

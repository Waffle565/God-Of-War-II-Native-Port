# gpu-wk: [vu1-kind] fight (lines 19-31) / gameplay (16-18) totals: ms per 10 s and us per run of the main kinds
import re, sys
L = [l for l in open(sys.argv[1], errors='replace') if l.startswith('[vu1-kind]')]
def win(a, b):
    S, tot = {}, 0.0
    for l in L[a:b]:
        m = re.match(r'\[vu1-kind\] 10s run ms ([\d.]+) vif ms ([\d.]+)', l)
        tot += float(m.group(1)) + float(m.group(2))
        for k, r, t, v in re.findall(r' k(\d+) runs (\d+) run ([\d.]+) vif ([\d.]+)', l):
            s = S.setdefault(int(k), [0, 0.0]); s[0] += int(r); s[1] += float(t) + float(v)
    n = max(1, len(L[a:b]))
    keys = [2, 4, 5, 11, 12, 18, 6, 33, 3, 255]
    return 'ms/10s %.0f | ' % (tot / n) + ' '.join('k%d %.2f' % (k, 1e3 * S[k][1] / S[k][0]) for k in keys if k in S and S[k][0])
print('fight', win(19, 31))
print('gameplay', win(16, 19))

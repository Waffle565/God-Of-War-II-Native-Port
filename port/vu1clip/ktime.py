# gow2-nat8: per kernel calls and mean ns / call over a session's [vu1pkt] ktime lines (GOW_VU1PKT_KTIME=1)
import sys, re, collections
for fn in sys.argv[1:]:
    c = collections.Counter(); t = collections.Counter()
    for line in open(fn, errors='replace'):
        if '[vu1pkt]' in line and ' ktime ' in line:
            toks = line.split(' ktime ', 1)[1].split()
            for i in range(0, len(toks) - 2, 3):
                k, n, ns = toks[i], int(toks[i + 1]), float(toks[i + 2])
                c[k] += n; t[k] += n * ns
    print(fn, ' '.join('%s %d %.0f' % (k, c[k], t[k] / c[k]) for k in sorted(c)), 'total_ms %.0f' % (sum(t.values()) / 1e6))

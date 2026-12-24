#!/usr/bin/env python3
"""eenat-L00: per-lot / per-function record counts of capture files (port/eenat/INTERFACE.md s. 6).
usage: python -I port/eenat/capstat.py <cap file>... [--min 50]"""
import collections, csv, os, struct, sys
args = [a for a in sys.argv[1:] if not a.startswith('--')]
mn = int(sys.argv[sys.argv.index('--min') + 1]) if '--min' in sys.argv else 50
args = [a for a in args if a != str(mn)]
n, size = collections.Counter(), collections.Counter()
for p in args:
    with open(p, 'rb') as f:
        while True:
            h = f.read(32)
            if len(h) < 32: break
            mg, e, cs, nr, call, rb, _ = struct.unpack('<IIIIQII', h)
            if mg != 0x31434E45: sys.exit('bad record in ' + p)
            f.seek(cs + rb, 1); n[e] += 1; size[e] += 32 + cs + rb
lots = collections.OrderedDict((int(r['entry'], 16), r['lot']) for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lots.csv'))))
print(f'records {sum(n.values())}, {sum(size.values()) / 1048576:.0f} MB, functions {sum(1 for e in lots if n[e])} of {len(lots)}')
by = collections.defaultdict(list)
for e, l in lots.items(): by[l].append(e)
for l in sorted(by):
    es = by[l]
    low = [f'{e:06X}:{n[e]}' for e in es if n[e] < mn]
    print(f'{l}: {len(es)} fns, {sum(1 for e in es if n[e] >= mn)} >= {mn}' + (f'; below: {" ".join(low)}' if low else ''))

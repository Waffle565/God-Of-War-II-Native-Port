#!/usr/bin/env python3
"""eenat-L00: per-lot / per-function record counts of capture files (port/eenat/INTERFACE.md s. 6).
usage: python -I port/eenat/capstat.py <cap file>... [--min 50] [--fns 14EE38,1379C8]
eenat-CAP: also the tail lots T01-T12 (rank/rank.csv): functions, captured (> 0 records), >= min; --fns: the record
counts of these functions."""
import collections, csv, os, struct, sys
args = [a for a in sys.argv[1:] if not a.startswith('--')]
mn = int(sys.argv[sys.argv.index('--min') + 1]) if '--min' in sys.argv else 50
args = [a for a in args if a != str(mn)]
if "--fns" in sys.argv: args = [a for a in args if a != sys.argv[sys.argv.index("--fns") + 1]]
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
tail = collections.defaultdict(list)
for r in csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'rank', 'rank.csv'))):
    if r['lot'].startswith('T'): tail[r['lot']].append(int(r['entry'], 16))
if any(n[e] for es in tail.values() for e in es):
    tot = [0, 0, 0]
    for l in sorted(tail):
        es = tail[l]; c = [len(es), sum(1 for e in es if n[e]), sum(1 for e in es if n[e] >= mn)]
        tot = [x + y for x, y in zip(tot, c)]
        print(f'{l}: {c[0]} fns, {c[1]} captured, {c[2]} >= {mn}')
    print(f'tail: {tot[0]} fns, {tot[1]} captured, {tot[2]} >= {mn}')
if '--fns' in sys.argv:
    print(' '.join(f'{x}:{n[int(x, 16)]}' for x in sys.argv[sys.argv.index('--fns') + 1].split(',')))

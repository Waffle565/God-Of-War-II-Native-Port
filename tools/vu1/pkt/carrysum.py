# gow2-nat20: carrymap output -> carried offsets per region (union over kinds / recordings), as ranges, with the
# writer classes (U = an UNPACK of an earlier run, R = an earlier run's store). usage: carrysum.py cm_*.txt
import re, sys, collections
reg = collections.defaultdict(lambda: collections.defaultdict(lambda: [0, 0, collections.Counter(), set()]))
kind = None
for fn in sys.argv[1:]:
    for l in open(fn):
        m = re.match(r'kind (-?\d+):', l)
        if m: kind = int(m.group(1)); continue
        m = re.match(r'\s+([HSOA])[+ ](\d+)\s+(\d+) runs lanes (\w+)\s+writers(.*)', l)
        if not m: continue
        r, off, runs, lanes, w = m.group(1), int(m.group(2)), int(m.group(3)), int(m.group(4), 16), m.group(5)
        e = reg[r][off]; e[0] += runs; e[1] |= lanes; e[3].add(kind)
        for x in w.split():
            name, n = x.rsplit(':', 1); e[2][name[0]] += int(n)
def ranges(offs):
    out, s, p = [], None, None
    for o in sorted(offs):
        if s is None: s = p = o
        elif o == p + 1: p = o
        else: out.append((s, p)); s = p = o
    if s is not None: out.append((s, p))
    return out
for r in 'HSOA':
    offs = reg[r]
    print(f'{r}: {len(offs)} qw:', ' '.join(f'{a}-{b}' if a != b else f'{a}' for a, b in ranges(offs)))
    for a, b in ranges(offs):
        runs = sum(offs[o][0] for o in range(a, b + 1)); lanes = 0; wr = collections.Counter(); ks = set()
        for o in range(a, b + 1): lanes |= offs[o][1]; wr.update(offs[o][2]); ks |= offs[o][3]
        print(f'   {a}-{b}: qw-runs {runs} lanes {lanes:x} writers {dict(wr)} kinds {sorted(ks)}')

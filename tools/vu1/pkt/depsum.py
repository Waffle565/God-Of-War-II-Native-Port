"""gow2-pkt: one line per nrun kind from deps.cpp outputs (deps.sh): runs, carried words per run, the ITOP-relative
qwords read (as ranges) and the slot-relative ones (count, the most common writers: vif-<d> = an UNPACK d runs back,
st-<d> = a store of the run d runs back). usage: depsum.py <deps*.txt ...>"""
import re
import sys
from collections import Counter


def ranges(xs):
    xs = sorted(set(xs))
    out, i = [], 0
    while i < len(xs):
        j = i
        while j + 1 < len(xs) and xs[j + 1] == xs[j] + 1:
            j += 1
        out.append(str(xs[i]) if i == j else '%d..%d' % (xs[i], xs[j]))
        i = j + 1
    return ','.join(out)


for path in sys.argv[1:]:
    lines = open(path).read().splitlines()
    if not lines:
        continue
    m = re.search(r'kind (\d+): (\d+) ran.*?avg ([\d.]+)', lines[0])
    if not m or m.group(2) == '0':
        continue
    kind, runs, avg = m.groups()
    itop, slot = [], []
    who = Counter()
    for ln in lines[3:]:
        p = ln.split()
        if len(p) < 6:
            continue
        q = int(p[2].split('.')[0])
        n = int(p[4])
        if n * 20 < int(runs):  # read by fewer than 5 % of the kind's runs
            continue
        (itop if p[0] == 'itop' else slot).append(q)
        for w in re.findall(r'\[(\S+) \S+ (\d+)\]', ln):
            who[re.sub(r'-\d+', '', w[0]) + ('-same-slot' if w[0].endswith('-3') else '')] += int(w[1])
    print('kind %s: %s runs, %s carried words/run; ITOP+ %s; slot qw %d (%s); writers %s' % (
        kind, runs, avg, ranges(itop) or '-', len(set(slot)), ranges(slot)[:80] or '-',
        ' '.join('%s:%d' % kv for kv in who.most_common(4))))

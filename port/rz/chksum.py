# gow2-rz: summary of a check run's [gs-rzchk] lines: last header (checks / verts / bad / skip / inputs-changed) and the
# bad samples tallied by family + mask (bit per compared word: 0-2 position x y z, 3-6 colour r g b a, 7-9 STQ, 10 slot/id)
# usage: python -I port/rz/chksum.py <log.txt>...
import sys, re, collections
for p in sys.argv[1:]:
    last = None; tally = collections.Counter(); hdr = []
    for ln in open(p, errors='replace'):
        if '[gs-rzchk] checks' in ln: last = ln.strip()
        elif '[gs-rzchk] bad' in ln:
            m = re.search(r'fam (\d+) mask (\w+)', ln)
            if m: tally[m.groups()] += 1
        elif '[gs-rzchk]' in ln and 'built' not in ln: hdr.append(ln.strip())
    print(p); print('  ', last)
    for h in hdr[:6]: print('  ', h[:200])
    for (f, mk), n in tally.most_common(): print('   fam %s mask %s: %d samples' % (f, mk, n))

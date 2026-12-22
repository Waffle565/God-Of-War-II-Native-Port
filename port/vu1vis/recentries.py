"""gow2-vu1vis: which nmisc::kEntries entries the replay records' programs hold (distinct programs only).
usage: recentries.py <misc.inl> <rec>..."""
import hashlib, re, sys, mmap
M = (1 << 64) - 1
def fnv(x):
    h = 1469598103934665603
    for c in x:
        h = ((h ^ c) * 1099511628211) & M
    return h
src = open(sys.argv[1]).read()
a = src.index('kEntries[] = {'); b = src.index('};', a)
ents = [(int(h, 16), int(l)) for h, l in re.findall(r'0x([0-9a-f]{16})ull, (\d+)u', src[a:b])]
lens = sorted(set(l for _, l in ents)); want = {h: i for i, (h, _) in enumerate(ents)}
code0 = bytes.fromhex('1c000e10ff020000')  # nop | iaddiu vi14, vi0, 28: the lit-family module prologue
R = 16 + 664 + 32768
for fn in sys.argv[2:]:
    seen = {}; found = {}
    with open(fn, 'rb') as f:
        m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        for r in range(len(m) // R):
            code = m[r * R + 680:r * R + 680 + 16384]
            k = hashlib.md5(code).digest()
            if k in seen:
                seen[k][1] += 1; continue
            hits = []
            for o in range(0x2800, 0x4000 - 64, 8):
                if code[o:o + 8] != code0:
                    continue
                for l in lens:
                    if o + l <= 16384:
                        h = fnv(code[o:o + l])
                        if h in want:
                            hits.append((o, want[h]))
            seen[k] = [hits, 1]
    for k, (hits, n) in seen.items():
        for o, i in hits:
            found.setdefault(i, [0, set()]); found[i][0] += n; found[i][1].add(hex(o))
    print(fn, len(seen), 'programs;', {('%016x' % ents[i][0])[:8]: (v[0], sorted(v[1])[:3]) for i, v in found.items()})

#!/usr/bin/env python3
"""gow2-nat35: linker section ordering file (ld --section-ordering-file) from console sampler runs.
usage: mkorder.py <symsm.gz (nm -S --defined-only -n, mangled)> <out.ld> <lo_ms> <hi_ms> <pcs.gz>[:cover%] ...
Per pcs file (in the order given: the first thread's functions first) its functions by samples, until cover% (default
99.5) of that thread's samples in the window; a function already placed keeps its first place. .crt0 stays first
(the ordered sections would otherwise precede the entry point). Prints the per-thread size of the hot region."""
import sys, gzip, bisect, collections
sp, out, lo, hi = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
syms = []
for l in gzip.open(sp, 'rt', errors='replace'):
    q = l.split()
    if len(q) == 4: syms.append((int(q[0], 16), int(q[1], 16), q[3]))
syms.sort(); ad = [s[0] for s in syms]
def look(a):
    i = bisect.bisect_right(ad, a) - 1
    while i >= 0 and not (syms[i][0] <= a < syms[i][0] + syms[i][1]):
        if syms[i][0] + 0x100000 < a: return None
        i -= 1
    return syms[i] if i >= 0 else None
placed, order, tot_sz = set(), [], 0
for arg in sys.argv[5:]:
    f, _, cov = arg.partition(':'); cov = float(cov) if cov else 99.5
    h = collections.Counter(); use = False; tot = 0; miss = 0
    for l in gzip.open(f, 'rt'):
        p = l.split()
        if not p: continue
        if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
        if use and p[0] != 'c':
            n = int(p[1]); tot += n; s = look(int(p[0], 16))
            if s: h[s] += n
            else: miss += n
    acc = 0; sz = 0; k = 0
    for s, n in h.most_common():
        if acc * 100.0 / (tot - miss) >= cov: break
        acc += n
        if s[2] in placed: continue
        placed.add(s[2]); order.append(s[2]); sz += s[1]; k += 1
    tot_sz += sz
    print('%s: samples %d (unmapped %d), %d functions new, %.1f KB new, hot region %.1f KB' % (f, tot, miss, k, sz / 1024, tot_sz / 1024))
with open(out, 'w') as o:
    o.write('/* gow2-nat35: hot functions of the console sampler profile first (port/nat35/mkorder.py) */\n.text : {\n  KEEP (*(.crt0))\n')
    for n in order:
        if n.endswith('.cold') or '.cold.' in n: continue
        if n in ('memcpy', 'memmove'): # newlib's aarch64 memcpy.S (memmove in the same object), in a plain .text
            if 'libc' not in placed: o.write('  *libc.a:libc_a-memcpy.o(.text .text.*)\n'); placed.add('libc')
            continue
        o.write('  *(.text.%s)\n' % n)
    o.write('}\n')
print('functions', len(order))

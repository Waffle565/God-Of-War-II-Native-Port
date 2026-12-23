#!/usr/bin/env python3
"""gow2-wprof: the mesh tag functions' samples split into key loop (raw-input loads, masks, AES rounds, fit / quad
tests, the packV of the quad vertices) vs the rest, by the outermost source line (KEYLINES of wprof.py, plus the
strip families' PackSse / fits lines); and the separate compact / lookup functions. Needs wprof.py's .a2l.gz cache.
usage: keysum.py <pcs.gz> <syms.gz> <lo_ms> <hi_ms> <frames>"""
import sys, gzip, bisect, collections, re
sys.path.insert(0, __import__('os').path.dirname(__file__))
import wprof
KEY = {'ps2_vu1_pkt_mesh_unlit.inl': [(430, 482)], 'ps2_vu1_pkt_mesh.inl': [(601, 632)],
       'ps2_vu1_pkt_mesh_strip.inl': [(93, 97)], 'ps2_vu1_pkt_mesh_stripa.inl': [(135, 139)],
       'ps2_vu1_pkt_mesh_wind.inl': [(129, 150)]}
TAGF = re.compile(r'meshu::tag$|mesh::tag<>$|meshs::tag<>$|meshg::tag<>$|meshsa::tag<>$|meshw::loopT<>$')
SEP = re.compile(r'meshu::packV|meshu::packAll|PackSse|KeyTab::find|KeyTab::hint|mesh::fits|mesh::aabs')
pcs, sp, lo, hi, fr = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), float(sys.argv[5])
syms = wprof.load_syms(sp); ad = [x[0] for x in syms]
sym = lambda a: syms[bisect.bisect_right(ad, a) - 1][1]
ch = {}
for l in gzip.open(pcs + '.a2l.gz', 'rt'):
    p = l.rstrip('\n').split('\t'); ch[int(p[0], 16)] = [tuple(x.split('|', 1)) for x in p[1:]]
use = False; win = 0; tot = 0; c = collections.Counter()
for l in gzip.open(pcs, 'rt'):
    p = l.split()
    if not p: continue
    if p[0] == 'w': use = lo <= int(p[1]) <= hi; win += use; continue
    if not use or p[0] == 'c': continue
    n = int(p[1]); tot += n; pc = int(p[0], 16); s = wprof.short(sym(pc))
    cc = ch.get(pc) or []
    if TAGF.search(s):
        f, ln = (cc[-1][1].rsplit(':', 1) + ['0'])[:2] if cc else ('?', '0')
        k = ln.isdigit() and any(x <= int(ln) <= y for x, y in KEY.get(f, []))
        c[('tag key loop' if k else 'tag rest', s)] += n
    elif SEP.search(s):
        c[('separate', s)] += n
ms = win * 5000.0 / tot / fr
g = collections.Counter()
for (a, s), n in sorted(c.items(), key=lambda kv: -kv[1]):
    g[a] += n; print('%-13s %6.3f ms/f  %s' % (a, n * ms, s))
for a, n in g.items(): print('TOTAL %-13s %6.3f ms/f' % (a, n * ms))

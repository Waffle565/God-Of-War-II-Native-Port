"""gow2-cmp5: mipmapped draws (TEX1.MXL > 0) of the last full frame of a PCSX2 GS dump: TEX1 fields, MIPTBP, LOD range
from the vertex Q (LOD = -log2(Q) * 2^L + K, PCSX2's GSVertexTrace rule). usage: python -I mipscan.py <dump.gs>..."""
import math, os, struct, sys
sys.argv.append('--merge')
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pcsx2cmp'))
import gsdump as g
op = g.Gs.packed
def packed(self, q, reg):
    if reg == 2:
        qq = struct.unpack('<f', struct.pack('<I', (q >> 64) & 0xFFFFFFFF))[0]
        self._q = qq
    op(self, q, reg)
ok = g.Gs.kick
def kick(self, xyz, raw=None):
    ok(self, xyz, raw)
    d = self.cur
    qv = abs(getattr(self, '_q', 1.0)) or 1e-30
    d['qmin'] = min(d.get('qmin', 1e30), qv); d['qmax'] = max(d.get('qmax', -1), qv)
g.Gs.packed = packed; g.Gs.kick = kick
for path in [a for a in sys.argv[1:] if a != '--merge']:
    fr = g.frames(path); gs = g.Gs()
    mt = {}
    ow = g.Gs.write
    for f in fr[:-1]:
        gs.draws = []; gs.cur = None
        for xi, (_, p, d) in enumerate(f): gs.path, gs.xfer = p, xi; gs.gif(d)
    n = 0
    for j, d in enumerate(gs.draws):
        prim, frame, zbuf, tex0, alpha, test, texa, clamp, tex1 = d['key']
        mxl = (tex1 >> 2) & 7
        if not (prim >> 4) & 1 or mxl == 0: continue
        n += 1
        K = (((tex1 >> 32) & 0xFFF) - (0x1000 if (tex1 >> 43) & 1 else 0)) / 16; L = (tex1 >> 19) & 3; lcm = tex1 & 1
        fst = (prim >> 8) & 1
        if lcm or fst: lo = hi = K
        else: lo, hi = -math.log2(d['qmax']) * (1 << L) + K, -math.log2(d['qmin']) * (1 << L) + K
        print('%s #%d tbp=%x psm=%x tw=%d th=%d mxl=%d mmag=%d mmin=%d mtba=%d lcm=%d L=%d K=%.2f fst=%d lod %.2f..%.2f verts=%d' % (
            os.path.basename(path), j + 1, tex0 & 0x3FFF, (tex0 >> 20) & 0x3F, (tex0 >> 26) & 15, (tex0 >> 30) & 15, mxl, (tex1 >> 5) & 1,
            (tex1 >> 6) & 7, (tex1 >> 9) & 1, lcm, L, K, fst, lo, hi, d['n']))
    print(os.path.basename(path), 'mipmapped draws', n, 'of', len(gs.draws))

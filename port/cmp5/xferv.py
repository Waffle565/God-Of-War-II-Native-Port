"""gow2-cmp5: every vertex (incl. ADC) of one GIF transfer of a PCSX2 GS dump's last full frame: xy, z, rgba, st/q or uv.
usage: python -I xferv.py <dump.gs> <xfer index>"""
import os, struct, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pcsx2cmp'))
import gsdump as g
fr = g.frames(sys.argv[1]); f = fr[-2]; xi = int(sys.argv[2])
gs = g.Gs(); st = [0, 0, 1.0, 0, 0]
op = g.Gs.packed
def packed(self, q, reg):
    lo, hi = q & 0xFFFFFFFFFFFFFFFF, q >> 64
    f2 = lambda v: struct.unpack('<f', struct.pack('<I', v & 0xFFFFFFFF))[0]
    if reg == 2: st[0], st[1], st[2] = f2(lo), f2(lo >> 32), f2(hi)
    if reg == 3: st[3], st[4] = (lo & 0x3FFF) / 16, ((lo >> 32) & 0x3FFF) / 16
    if reg in (4, 5):
        print('  xy %.2f %.2f z=%x adc=%d rgba=%08x st=%.4f,%.4f q=%.4f uv=%.1f,%.1f' % ((lo & 0xFFFF) / 16, ((lo >> 32) & 0xFFFF) / 16, hi & 0xFFFFFFFF if reg == 5 else (hi >> 4) & 0xFFFFFF, (hi >> 47) & 1, self.rgba & 0xFFFFFFFF, *st))
    op(self, q, reg)
g.Gs.packed = packed
p, d = f[xi][1], f[xi][2]
gs.gif(d)

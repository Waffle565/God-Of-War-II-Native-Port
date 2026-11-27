"""gow2-cmp5: vertices (x, y, z, rgba) of chosen merged draws of the last full frame of a PCSX2 GS dump.
usage: python -I dverts.py <dump.gs> <draw#> [<draw#> ...]   (numbers as gsdump.py --merge prints them)"""
import os, sys
sys.argv.append('--merge')
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'pcsx2cmp'))
import gsdump as g
orig = g.Gs.kick
def kick(self, xyz, raw=None):
    orig(self, xyz, raw)
    c = (self.prim >> 9) & 1
    off = self.r.get('XYOFFSET_2' if c else 'XYOFFSET_1', 0)
    self.cur.setdefault('v', []).append((((xyz & 0xFFFF) - (off & 0xFFFF)) / 16.0, (((xyz >> 16) & 0xFFFF) - ((off >> 32) & 0xFFFF)) / 16.0, xyz >> 32, self.rgba & 0xFFFFFFFF))
g.Gs.kick = kick
fr = g.frames(sys.argv[1])
gs = g.Gs()
for i, f in enumerate(fr):
    gs.draws = []; gs.uploads = []; gs.cur = None
    for xi, (_, pth, dd) in enumerate(f):
        gs.path, gs.xfer = pth, xi
        gs.gif(dd)
    if i == len(fr) - 2:
        break
for a in sys.argv[2:]:
    if a == '--merge': continue
    dr = gs.draws[int(a) - 1]
    print('#', a, 'n', dr['n'])
    for v in dr.get('v', []): print('  %.1f %.1f z=%x rgba=%08x' % v)

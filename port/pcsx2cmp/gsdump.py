"""Draw list of a PCSX2 GS dump (.gs, uncompressed; F6 = GSDumpSingleFrame in our ini).

usage: python -I gsdump.py <dump.gs> [--frame N] [--all]
Walks the GIF packets of every transfer (PATH1/2/3) and prints one line per draw batch (a run of vertex kicks with the
same state), in the port's `[gs-hw-dump]` terms: fbp fbw fpsm zbp tme tbp tbw tpsm cbp test alpha fbmsk verts, bbox of
the XY (pixels, offset removed). Vsync packets split frames; by default only the last complete frame is printed.
PCSX2 is only read as an outside reference here (docs/pcsx2-compare.md).
"""
import struct
import sys

MERGE = '--merge' in sys.argv  # consecutive batches with the same state as one draw (as the port's dump counts them)

REGN = {0x00: 'PRIM', 0x06: 'TEX0_1', 0x07: 'TEX0_2', 0x08: 'CLAMP_1', 0x09: 'CLAMP_2', 0x14: 'TEX1_1', 0x15: 'TEX1_2',
        0x18: 'XYOFFSET_1', 0x19: 'XYOFFSET_2', 0x1A: 'PRMODECONT', 0x1B: 'PRMODE', 0x3B: 'TEXA', 0x3D: 'FOGCOL',
        0x40: 'SCISSOR_1', 0x41: 'SCISSOR_2', 0x42: 'ALPHA_1', 0x43: 'ALPHA_2', 0x44: 'DIMX', 0x45: 'DTHE',
        0x46: 'COLCLAMP', 0x47: 'TEST_1', 0x48: 'TEST_2', 0x49: 'PABE', 0x4A: 'FBA_1', 0x4B: 'FBA_2', 0x4C: 'FRAME_1',
        0x4D: 'FRAME_2', 0x4E: 'ZBUF_1', 0x4F: 'ZBUF_2', 0x50: 'BITBLTBUF', 0x51: 'TRXPOS', 0x52: 'TRXREG',
        0x53: 'TRXDIR', 0x3F: 'TEXFLUSH'}


class Gs:
    def __init__(self):
        self.r = {}
        self.prim = 0
        self.draws = []
        self.cur = None
        self.xy = []
        self.uploads = []
        self.q = 1.0
        self.rgba = 0
        self.path = -1
        self.xfer = -1

    def key(self):
        c = (self.prim >> 9) & 1
        g = lambda n: self.r.get(n + ('_2' if c else '_1'), 0)
        return (self.prim & 0x7FF, g('FRAME'), g('ZBUF'), g('TEX0'), g('ALPHA'), g('TEST'), self.r.get('TEXA', 0), g('CLAMP'), g('TEX1'))

    def kick(self, xyz, raw=None):
        k = self.key()
        if self.cur is None and MERGE and self.draws and self.draws[-1]['key'] == k:
            self.cur = self.draws[-1]
        if self.cur is None or self.cur['key'] != k:
            self.cur = {'key': k, 'n': 0, 'x0': 1e9, 'x1': -1e9, 'y0': 1e9, 'y1': -1e9, 'z0': 1 << 33, 'z1': -1, 'rgba': self.rgba, 'path': self.path, 'xfer': self.xfer}
            self.draws.append(self.cur)
        c = (self.prim >> 9) & 1
        off = self.r.get('XYOFFSET_2' if c else 'XYOFFSET_1', 0)
        x = ((xyz & 0xFFFF) - (off & 0xFFFF)) / 16.0
        y = (((xyz >> 16) & 0xFFFF) - ((off >> 32) & 0xFFFF)) / 16.0
        z = xyz >> 32
        d = self.cur
        d['n'] += 1
        d['x0'], d['x1'] = min(d['x0'], x), max(d['x1'], x)
        d['y0'], d['y1'] = min(d['y0'], y), max(d['y1'], y)
        d['z0'], d['z1'] = min(d['z0'], z), max(d['z1'], z)

    def write(self, a, v):
        if a == 0x00:
            self.prim = v
            self.cur = None
            return
        if a == 0x01:
            self.rgba = v
            return
        if a in (0x04, 0x05, 0x0C, 0x0D):  # XYZF2 XYZ2 XYZF3 XYZ3 (A+D form)
            xyz = v if a in (0x05, 0x0D) else (v & 0xFFFFFFFF) | (((v >> 32) & 0xFFFFFF) << 32)
            if a in (0x04, 0x05):
                self.kick(xyz)
            return
        n = REGN.get(a)
        if n is None:
            return
        if n == 'TRXDIR':
            b = self.r.get('BITBLTBUF', 0)
            t = self.r.get('TRXREG', 0)
            self.uploads.append((len(self.draws), (b >> 32) & 0x3FFF, (b >> 48) & 0x3F, (b >> 56) & 0x3F, t & 0xFFF, (t >> 32) & 0xFFF))
        self.r[n] = v
        self.cur = None

    def packed(self, q, reg):
        lo, hi = q & 0xFFFFFFFFFFFFFFFF, q >> 64
        if reg == 0x0:
            self.write(0x00, lo & 0x7FF)
        elif reg == 0x1:
            self.rgba = (lo & 0xFF) | (((lo >> 32) & 0xFF) << 8) | ((hi & 0xFF) << 16) | (((hi >> 32) & 0xFF) << 24)
        elif reg == 0x2:
            self.q = struct.unpack('<f', struct.pack('<I', hi & 0xFFFFFFFF))[0]
        elif reg == 0x3:
            pass
        elif reg in (0x4, 0x5):
            x, y = lo & 0xFFFF, (lo >> 32) & 0xFFFF
            if reg == 0x5:
                z = hi & 0xFFFFFFFF
                adc = (hi >> 47) & 1
            else:
                z = (hi >> 4) & 0xFFFFFF
                adc = (hi >> 47) & 1
            if not adc:
                self.kick(x | (y << 16) | (z << 32))
        elif reg in (0x6, 0x7, 0x8, 0x9):
            self.write({6: 0x06, 7: 0x07, 8: 0x08, 9: 0x09}[reg], lo)
        elif reg == 0xE:
            self.write(hi & 0xFF, lo)

    def gif(self, data):
        o, n = 0, len(data)
        while o + 16 <= n:
            tag = int.from_bytes(data[o:o + 16], 'little')
            o += 16
            nloop = tag & 0x7FFF
            pre = (tag >> 46) & 1
            flg = (tag >> 58) & 3
            nreg = (tag >> 60) & 0xF or 16
            regs = [(tag >> (64 + 4 * i)) & 0xF for i in range(nreg)]
            if pre and flg != 2:
                self.write(0x00, (tag >> 47) & 0x7FF)
            if flg == 0:
                for _ in range(nloop):
                    for r in regs:
                        if o + 16 > n:
                            return
                        self.packed(int.from_bytes(data[o:o + 16], 'little'), r)
                        o += 16
            elif flg == 1:
                cnt = nloop * nreg
                for i in range(cnt):
                    if o + 8 > n:
                        return
                    v = int.from_bytes(data[o:o + 8], 'little')
                    o += 8
                    r = regs[i % nreg]
                    if r == 0x0:
                        self.write(0x00, v & 0x7FF)
                    elif r == 0x1:
                        self.rgba = v & 0xFFFFFFFF
                    elif r in (0x4, 0x5, 0xC, 0xD):
                        self.write({4: 0x04, 5: 0x05, 0xC: 0x0C, 0xD: 0x0D}[r], v)
                    elif r in (6, 7, 8, 9):
                        self.write(r, v)
                if cnt & 1:
                    o += 8
            else:
                o += nloop * 16


def frames(path):
    b = open(path, 'rb').read()
    o = 0
    if struct.unpack_from('<I', b, 0)[0] == 0xFFFFFFFF:
        hsize = struct.unpack_from('<I', b, 4)[0]
        state_size = struct.unpack_from('<I', b, 12)[0]
        o = 8 + hsize + state_size + 8192
    else:
        raise SystemExit('old dump format not handled')
    out = [[]]
    while o < len(b):
        t = b[o]
        o += 1
        if t == 0:
            path_, size = b[o], struct.unpack_from('<I', b, o + 1)[0]
            o += 5
            out[-1].append(('T', path_, b[o:o + size]))
            o += size
        elif t == 1:
            o += 1
            out.append([])
        elif t == 2:
            o += 4
        elif t == 3:
            o += 8192
        else:
            raise SystemExit(f'bad packet {t} at {o - 1}')
    return out


def main():
    path = sys.argv[1]
    fr = frames(path)
    sel = int(sys.argv[sys.argv.index('--frame') + 1]) if '--frame' in sys.argv else None
    print(f'# {len(fr)} frames, transfers per frame {[len(f) for f in fr]}')
    g = Gs()
    for i, f in enumerate(fr):
        g.draws = []
        g.uploads = []
        g.cur = None
        for xi, (_, p, d) in enumerate(f):
            g.path, g.xfer = p, xi
            g.gif(d)
        if sel is not None and i != sel:
            continue
        if sel is None and '--all' not in sys.argv and i != len(fr) - 2:
            continue
        print(f'## frame {i}: {len(g.draws)} draws, {sum(d["n"] for d in g.draws)} vertices, {len(g.uploads)} uploads')
        for j, d in enumerate(g.draws):
            prim, frame, zbuf, tex0, alpha, test, texa, clamp, tex1 = d['key']
            tme = (prim >> 4) & 1
            print(f'#{j + 1} verts={d["n"]} prim={prim & 7} fbp={frame & 0x1FF} fbw={(frame >> 16) & 0x3F} '
                  f'fpsm={(frame >> 24) & 0x3F:x} fbmsk={frame >> 32:x} zbp={zbuf & 0x1FF:x} zmsk={(zbuf >> 32) & 1} '
                  f'tme={tme} tbp={tex0 & 0x3FFF:x} tbw={(tex0 >> 14) & 0x3F} tpsm={(tex0 >> 20) & 0x3F} '
                  f'{1 << ((tex0 >> 26) & 0xF)}x{1 << ((tex0 >> 30) & 0xF)} tcc={(tex0 >> 34) & 1} tfx={(tex0 >> 35) & 3} '
                  f'cbp={(tex0 >> 37) & 0x3FFF:x} abe={(prim >> 6) & 1} fge={(prim >> 5) & 1} alpha={alpha:x} test={test:x} '
                  f'ta0={texa & 0xFF:x} aem={(texa >> 15) & 1} ta1={(texa >> 32) & 0xFF:x} '
                  f'bb={d["x0"]:.0f}-{d["x1"]:.0f},{d["y0"]:.0f}-{d["y1"]:.0f} z={d["z0"]:x}-{d["z1"]:x} rgba0={d["rgba"]:08x} path={d["path"]} xfer={d["xfer"]}')
        if '--uploads' in sys.argv:
            for u in g.uploads:
                print(f'upload before draw {u[0] + 1}: dbp={u[1]:x} dbw={u[2]} dpsm={u[3]:x} {u[4]}x{u[5]}')


if __name__ == '__main__':
    main()

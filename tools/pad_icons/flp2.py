"""God of War II WAD / FLP / mesh readers for tools/pad_icons (docs/switch.md "Button icons").

Formats from mogaika/god_of_war_browser (pack/wad, pack/wad/flp, pack/wad/mesh, GoW II branches), checked on
R_PERMA.WAD (FLP_HUDA) and R_SHELLA.WAD (FLP_ShellA): the parser reaches the string table exactly.
"""
import struct

U16 = lambda d, o: struct.unpack_from('<H', d, o)[0]  # noqa: E731
U32 = lambda d, o: struct.unpack_from('<I', d, o)[0]  # noqa: E731


# ---- WAD --------------------------------------------------------------------------------------------------------
def wad_chunks(d):
    """[(pos, tag, flags, size, name)]: 32-byte headers (u16 tag, u16 flags, u32 size, name[24]), bodies 16-aligned.
    Tag 0 (entity / heap counts) carries a value in `size` and no body. Tag 1 = server instance (body starts with
    the u32 server id; size 0 = a reference by name inside a group), 2 / 3 = group start / end."""
    out, p = [], 0
    while p + 32 <= len(d):
        tag, fl, sz = struct.unpack_from('<HHI', d, p)
        out.append((p, tag, fl, sz, d[p + 8:p + 32].split(b'\0')[0].decode('latin1')))
        p = (p + 32 + (0 if tag == 0 else sz) + 15) & ~15
    if p != len(d) and (p + 15) & ~15 != (len(d) + 15) & ~15:
        raise ValueError(f'WAD walk ended at {p:#x}, size {len(d):#x}')
    return out


def chunk(tag, flags, name, body):
    head = struct.pack('<HHI', tag, flags, len(body)) + name.encode().ljust(24, b'\0')
    return head + body + b'\0' * (-len(body) % 16)


# ---- mesh (MDL_<x>_0, server 0x1000f) ---------------------------------------------------------------------------
class Mesh:
    def __init__(self, m):
        if U32(m, 0) != 0x1000f:
            raise ValueError('not a GoW II mesh')
        self.m = m
        end, n = U32(m, 4), U16(m, 8)
        self.parts = [U32(m, 0x18 + 4 * i) for i in range(n)] + [end]

    def objects(self, pi):
        m, p, pe = self.m, self.parts[pi], self.parts[pi + 1]
        ng = U16(m, p + 2)
        gs = [p + U32(m, p + 4 + 4 * i) for i in range(ng)] + [pe]
        out = []
        for gi in range(ng):
            g = gs[gi]
            no = U16(m, g + 4)
            os_ = [g + U32(m, g + 8 + 4 * i) for i in range(no)] + [gs[gi + 1]]
            out += [(os_[i], os_[i + 1]) for i in range(no)]
        return out

    def verts(self, pi):
        """per object: (positions, uvs) from the VIF UNPACKs (V4-16 positions 0x6d, V2-16 UVs 0x65)"""
        res = []
        for o, oe in self.objects(pi):
            d = self.m[o + 0x20:oe]
            q, pts, uvs = 0, [], []
            while q + 4 <= len(d):
                c = U32(d, q)
                cmd, num = (c >> 24) & 0x7f, (c >> 16) & 0xff
                if cmd == 0x6d and num and q + 4 + num * 8 <= len(d):
                    pts += [struct.unpack_from('<2h', d, q + 4 + 8 * i) for i in range(num)]
                    q += 4 + num * 8
                elif cmd == 0x65 and num and q + 4 + num * 4 <= len(d):
                    uvs += [struct.unpack_from('<2h', d, q + 4 + 4 * i) for i in range(num)]
                    q += 4 + num * 4
                else:
                    q += 4
            res.append((pts, uvs))
        return res


def bounds(pts):
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


# ---- FLP (server 0x1b) ------------------------------------------------------------------------------------------
class FLP:
    """GoW II FLP body, parsed in the game's order (header 0x5c, then the arrays one after another).
    Handler = (array type, index): 1 mesh ref, 2 font, 3 static label, 4 dynamic label, 6 sprite (data6),
    7 sprite (data7). Mesh ref (8 bytes): +4 u16 mesh part, +6 u16 material count; material (8): u32 colour,
    u32 texture = index into the go<flp> object's group (entry 1 + index)."""

    def __init__(self, d):
        if U32(d, 0) != 0x1b:
            raise ValueError('not a GoW II FLP')
        self.d = d
        self.counts = [U32(d, o) for o in (0x38, 0x3c, 0x40, 0x44, 0x48, 0x4c, 0x50)]
        self.ntrans, self.nblend, self.strsize = U16(d, 0x54), U16(d, 0x56), U32(d, 0x58)
        self.p = 0x5c
        self.handlers = [struct.unpack_from('<HH', d, self.p + 4 * i) for i in range(self.counts[0])]
        self.p += 4 * self.counts[0]
        self.meshrefs = self._meshrefs(self.counts[1])
        recs = [self._take(0x24) for _ in range(self.counts[2])]
        for r in recs:  # fonts
            chars, flags = U32(d, r + 0x10), U16(d, r + 0x20)
            if flags & 6:
                self._meshrefs(chars)
            self._take(2 * chars)
            self._pad()
            self._take(2 * (0x100 if flags & 1 else chars))
            self._pad()
        self.labels = []
        recs = [self._take(0x1c) for _ in range(self.counts[3])]
        for r in recs:  # static labels: render commands
            self.labels.append((r, self._take(U32(d, r + 0x18))))
            self._pad()
        self.dynamic = [self._take(0x20) for _ in range(self.counts[4])]
        self.sprites6, self.sprites = [], []
        recs = [self._take(0xc) for _ in range(self.counts[5])]
        for r in recs:
            self._pad()
            self.sprites6.append(self._sub1(self._take(0x18)))
            for x in [self._take(0x10) for _ in range(U16(d, r + 8))]:
                self._pad()
                self._take(U32(d, x + 4))
        self._pad()
        recs = [self._take(0x18) for _ in range(self.counts[6])]
        self.sprites = [self._sub1(r) for r in recs]
        self._pad()
        self.root = self._sub1(self._take(0x18))
        self._pad()
        self.trans = self.p
        self.blend = self.trans + 0x14 * self.ntrans
        self.strs = self.blend + 8 * self.nblend
        if len(d) - self.strs != self.strsize:
            raise ValueError(f'FLP layout not understood: strings at {self.strs:#x}, size {self.strsize:#x}, '
                             f'body {len(d):#x}')

    def _take(self, n):
        o = self.p
        self.p += n
        return o

    def _pad(self):
        self.p = (self.p + 3) & ~3

    def _meshrefs(self, n):
        recs = [self._take(8) for _ in range(n)]
        return [(r, [self._take(8) for _ in range(U16(self.d, r + 6))]) for r in recs]

    def _sub1(self, r):
        """element animations: per element its key frames (offsets of 0xa-byte records)"""
        d = self.d
        self._pad()
        els = []
        for e in [self._take(8) for _ in range(U16(d, r + 0xa))]:
            els.append(e)
        els = [self._keys(e) for e in els]
        self._pad()
        for lab in [self._take(0xc) for _ in range(U16(d, r + 0xc))]:
            self._pad()
            for x in [self._take(8) for _ in range(U16(d, lab + 6))]:
                self._pad()
                self._take(U32(d, x + 4))
        return els

    def _keys(self, e):
        self._pad()
        return [self._take(0xa) for _ in range(U16(self.d, e + 6))]

    def name(self, off):
        if off in (0xffff, 0xffffffff) or off >= self.strsize:
            return None
        return self.d[self.strs + off:self.d.index(b'\0', self.strs + off)].decode('latin1')

    def all_sprites(self):
        return self.sprites6 + self.sprites + [self.root]

    def keyframes(self):
        for els in self.all_sprites():
            for ks in els:
                yield from ks

    def target(self, k):
        h = U16(self.d, k + 2)
        return self.handlers[h] if h < len(self.handlers) else None

    def sprite_of(self, t):
        if not t:
            return None
        if t[0] == 7 and t[1] < len(self.sprites):
            return self.sprites[t[1]]
        if t[0] == 6 and t[1] < len(self.sprites6):
            return self.sprites6[t[1]]
        return None

    def transform(self, i):
        if i >= self.ntrans:
            return (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
        o = self.trans + 0x14 * i
        m = [x / 65536 for x in struct.unpack_from('<4i', self.d, o)]
        ox, oy = struct.unpack_from('<2h', self.d, o + 16)
        return (*m, float(ox), float(oy))  # offsets in mesh units (1/16 pixel)

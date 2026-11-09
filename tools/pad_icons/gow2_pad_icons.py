"""Nintendo Switch button icons for God of War II (docs/switch.md "Button icons").

The game draws its button prompts (menu legends "= Select", the Power Up screen, tutorial text tags [XButton], the
QTE prompts) as Flash sprites inside FLP_HUDA (R_PERMA.WAD) and FLP_ShellA (R_SHELLA.WAD): XButton, CircleButton,
SquareButton, TriangleButton (a dark disc body + an untextured flat-colour symbol mesh), the QTE variants XBtn,
CircleBtn, SquareBtn, TriangleBtn (glow quads + a three-colour symbol), and L1/R1/L2/R2/L3/R3 (a body + a dynamic
label whose text a frame script sets: push "/:StaticTextL1", push "L1", setVariable). Same design as GoW1
(GoW1 repo tools/gow_pad_icons.py), GoW II formats (tools/pad_icons/flp2.py).

The rewrite (Switch layout of the runtime's ps2_pad.cpp: A = Cross, B = Circle, X = Square, Y = Triangle,
L/R/ZL/ZR = L1/R1/L2/R2, LS/RS = L3/R3):
- four 64x64 8-bit letter textures (white, dark outline) + one shared palette are added as GFX_/PAL_/TXR_PAD_<l>
  chunks in front of the Flash chunk's MDL group, and referenced (size-0 entries) at the end of the go<flp>
  object's group: a GoW II FLP material names its texture by index into that group (entry 1 + index);
- each symbol's mesh reference points at a centred full-UV quad part of the same mesh with the letter texture;
- every key frame drawing a symbol gets a transformation (old one times the fit of the quad onto the button body;
  equal ones are stored once) appended to the FLP's table;
- the label scripts' value strings point at new strings "L", "R", "ZL", "ZR", "LS", "RS" appended to the string
  table (the old strings are shared with sprite names and stay).

usage: python -I tools/pad_icons/gow2_pad_icons.py <WAD in> <WAD out>
       python -I tools/pad_icons/gow2_pad_icons.py --preview <out.png>
"""
import math
import os
import re
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # python -I leaves the script folder out
from flp2 import FLP, U16, U32, Mesh, bounds, chunk, wad_chunks  # noqa: E402

LETTER_PREFIX = [('XB', 'A'), ('Circle', 'B'), ('Square', 'X'), ('Triangle', 'Y')]  # sprite names -> letter
LABELS = {'L1': 'L', 'R1': 'R', 'L2': 'ZL', 'R2': 'ZR', 'L3': 'LS', 'R3': 'RS'}
SIZE = 64          # texture size (a HUD button is ~54 PS2 pixels)
GLYPH = 0.58       # letter box / texture (the PS2 symbol covers ~60 % of the disc)
STROKE = 0.18      # stroke width / letter box
OUTLINE = 0.06     # dark outline / letter box


# ---- letters (as GoW1) ------------------------------------------------------------------------------------------
def _arc(cx, cy, r, a0, a1, n=10):
    pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
            cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
    return list(zip(pts, pts[1:]))


STROKES = {  # segments in a unit box, y down
    'A': [((0.5, 0.1), (0.17, 0.9)), ((0.5, 0.1), (0.83, 0.9)), ((0.31, 0.62), (0.69, 0.62))],
    'X': [((0.2, 0.1), (0.8, 0.9)), ((0.8, 0.1), (0.2, 0.9))],
    'Y': [((0.2, 0.1), (0.5, 0.5)), ((0.8, 0.1), (0.5, 0.5)), ((0.5, 0.5), (0.5, 0.9))],
    'B': [((0.26, 0.1), (0.26, 0.9)), ((0.26, 0.1), (0.55, 0.1)), ((0.26, 0.5), (0.58, 0.5)),
          ((0.26, 0.9), (0.6, 0.9))] + _arc(0.55, 0.3, 0.2, -90, 90) + _arc(0.6, 0.7, 0.2, -90, 90),
}


def _dist(px, py, seg):
    (ax, ay), (bx, by) = seg
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy or 1)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def letter_pixels(ch, size=SIZE, ss=4):
    """per pixel (fill, outline) coverage in 0..15: 16 x 16 = the 256 palette entries"""
    segs = STROKES[ch]
    box, x0 = GLYPH * size, (1 - GLYPH) * size / 2
    hw, ow = STROKE / 2, STROKE / 2 + OUTLINE
    out = []
    for y in range(size):
        for x in range(size):
            fill = edge = 0
            for sy in range(ss):
                for sx in range(ss):
                    u = (x + (sx + 0.5) / ss - x0) / box
                    v = (y + (sy + 0.5) / ss - x0) / box
                    if -0.2 < u < 1.2 and -0.2 < v < 1.2:
                        d = min(_dist(u, v, s) for s in segs)
                        fill += d <= hw
                        edge += d <= ow
            n = ss * ss
            out.append((round(15 * fill / n), round(15 * edge / n)))
    return out


def palette():
    """index = outline coverage * 16 + fill coverage: white letter over a dark outline, alpha = outline coverage"""
    pal = []
    for i in range(256):
        edge, fill = i >> 4, i & 15
        k = fill / edge if edge else 0.0
        g = round(0x18 + (0xf4 - 0x18) * min(1.0, k))
        pal.append((g, g, g, round(0x80 * edge / 15)))
    return pal


def letter_indices(ch, size=SIZE):
    return bytes(min(e, 15) * 16 + min(f, e) for f, e in letter_pixels(ch, size))


def png(path, w, h, rgba):
    raw = b''.join(b'\0' + bytes(rgba[y * w * 4:(y + 1) * w * 4]) for y in range(h))
    ck = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))  # noqa: E731
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + ck(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                           + ck(b'IDAT', zlib.compress(raw, 9)) + ck(b'IEND', b''))


# ---- texture chunks (GoW II: server 0xc GFX/PAL with flags 3, server 7 TXR) -------------------------------------
def palette_chunk():
    pal = palette()
    stored = [None] * 256
    for i in range(256):  # CSM1: entries 8-15 and 16-23 of every 32 swap places
        stored[(i & 0xE7) | ((i & 8) << 1) | ((i & 16) >> 1)] = pal[i]
    return chunk(1, 3, 'PAL_PAD', struct.pack('<6I', 12, 16, 16, 0, 32, 1) + b''.join(bytes(c) for c in stored))


def texture_chunks(ch, txr_tail, size=SIZE):
    name = f'PAD_{ch}'
    # encoding 2 = linear PSMT8H indices (what the HUD's own 8-bit textures use)
    gfx = struct.pack('<6I', 12, size, size, 2, 8, 1) + letter_indices(ch, size)
    txr = struct.pack('<I', 7) + f'GFX_{name}'.encode().ljust(24, b'\0') + b'PAL_PAD'.ljust(24, b'\0') + txr_tail
    return chunk(1, 3, f'GFX_{name}', gfx) + chunk(1, 0, f'TXR_{name}', txr)


# ---- transforms -------------------------------------------------------------------------------------------------
def compose(a, b):
    m0, m1, m2, m3, ox, oy = a
    n0, n1, n2, n3, px, py = b
    return (m0 * n0 + m2 * n1, m1 * n0 + m3 * n1, m0 * n2 + m2 * n3, m1 * n2 + m3 * n3,
            m0 * px + m2 * py + ox, m1 * px + m3 * py + oy)


def inverse(a):
    m0, m1, m2, m3, ox, oy = a
    det = m0 * m3 - m1 * m2
    i0, i1, i2, i3 = m3 / det, -m1 / det, -m2 / det, m0 / det
    return (i0, i1, i2, i3, -(i0 * ox + i2 * oy), -(i1 * ox + i3 * oy))


def pack_transform(t):
    m0, m1, m2, m3, ox, oy = t
    return struct.pack('<4i2h', *[round(x * 65536) for x in (m0, m1, m2, m3)], round(ox), round(oy))


# ---- FLP patch --------------------------------------------------------------------------------------------------
def quad_part(mesh):
    """the largest centred single-object 4-vertex quad with full UVs (HUD/Shell: +-960)"""
    best = None
    for pi in range(len(mesh.parts) - 1):
        try:
            v = mesh.verts(pi)
        except (struct.error, IndexError):
            continue
        if len(v) != 1 or len(v[0][0]) != 4 or len(v[0][1]) != 4:
            continue
        (pts, uvs), = v
        b, ub = bounds(pts), bounds(uvs)
        if ub[0] == 0 and ub[1] == 0 and ub[2] >= 4095 and ub[3] >= 4095 and b[0] == -b[2] and b[1] == -b[3] \
                and b[2] == b[3] and (best is None or b[2] > best[1]):
            best = (pi, b[2])
    return best


def letter_of(name):
    for prefix, ch in LETTER_PREFIX:
        if name and name.startswith(prefix):
            return ch
    return None


def patch_flp(data, mesh, tex_index):
    """returns (new FLP body, letters used, report). tex_index(letter) = the material texture index."""
    f = FLP(data)
    d = data
    quad = quad_part(mesh)
    if quad is None:
        raise ValueError('no full-UV quad part in the mesh')
    qpart, qhalf = quad
    material = lambda i: [(U32(d, m), U32(d, m + 4)) for m in f.meshrefs[i][1]]  # noqa: E731
    textured = lambda i: any(t != 0xffffffff for _, t in material(i))  # noqa: E731

    def button(els):
        """(body, symbol) = ((meshref, first key frame), ...) of a textured part and of an untextured part"""
        body = symbol = None
        for ks in els:
            t = f.target(ks[0]) if ks else None
            if not t or t[0] != 1 or not f.meshrefs[t[1]][1]:
                continue
            if textured(t[1]):
                body = body or (t[1], ks[0])
            elif symbol is None:
                symbol = (t[1], ks[0])
        return (body, symbol) if body and symbol else None

    def unwrap(els):
        while els is not None and len(els) == 1 and els[0] and f.sprite_of(f.target(els[0][0])) is not None:
            els = f.sprite_of(f.target(els[0][0]))  # a wrapper sprite around the button
        return els

    # symbol colour -> letter, from the sprites named after a face button
    colour = {}
    for k in f.keyframes():
        ch = letter_of(f.name(U16(d, k + 8)))
        if not ch:
            continue
        els = unwrap(f.sprite_of(f.target(k)))
        b = button(els) if els else None
        if b:
            c = material(b[1][0])[0][0]
            if colour.get(c, ch) != ch:
                raise ValueError(f'symbol colour {c:#x} named {colour[c]} and {ch}')
            colour[c] = ch
    symbols = {}  # meshref -> (letter, fit transform in symbol space)
    for els in f.all_sprites():
        b = button(els)
        if not b:
            continue
        body, symbol = b
        ch = colour.get(material(symbol[0])[0][0])
        if ch is None or symbol[0] in symbols:
            continue
        bpart = struct.unpack_from('<h', d, f.meshrefs[body[0]][0] + 4)[0]
        objs = mesh.verts(bpart)
        mats = material(body[0])
        tex = [p for (p, uv), (_, t) in zip(objs, mats) if t != 0xffffffff and p] or [p for p, uv in objs if uv]
        x0, y0, x1, y1 = bounds(tex[0])
        fit = ((x1 - x0) / (2 * qhalf), 0.0, 0.0, (y1 - y0) / (2 * qhalf), (x0 + x1) / 2, (y0 + y1) / 2)
        to_symbol = compose(inverse(f.transform(U16(d, symbol[1] + 4))), f.transform(U16(d, body[1] + 4)))
        symbols[symbol[0]] = (ch, compose(to_symbol, fit))

    out = bytearray(d)
    for i, (ch, _) in symbols.items():
        r, mats = f.meshrefs[i]
        struct.pack_into('<h', out, r + 4, qpart)
        struct.pack_into('<II', out, mats[0], 0xffffffff, tex_index(ch))
    # new transformations, each stored once
    new, index, by_value = [], {}, {}
    for i in range(f.ntrans):
        by_value.setdefault(d[f.trans + 0x14 * i:f.trans + 0x14 * (i + 1)], i)
    drawn = 0
    for k in f.keyframes():
        t = f.target(k)
        if not t or t[0] != 1 or t[1] not in symbols:
            continue
        key = (U16(d, k + 4), t[1])
        if key not in index:
            packed = pack_transform(compose(f.transform(key[0]), symbols[t[1]][1]))
            if packed not in by_value:
                by_value[packed] = f.ntrans + len(new)
                new.append(packed)
            index[key] = by_value[packed]
        struct.pack_into('<H', out, k + 4, index[key])
        drawn += 1
    if f.ntrans + len(new) > 0xffff:
        raise ValueError('transformation table full')
    # shoulder labels: push "/:StaticText<b>"; push "<b>"; setVariable -> the value points at a new string
    strings = b''
    labels = {}
    S = d[f.strs:]
    for old, newtext in LABELS.items():
        var = S.find(b'\0/:StaticText' + old.encode() + b'\0')
        val = S.find(b'\0' + old.encode() + b'\0')
        if var < 0 or val < 0:
            continue
        pat = b'\x96\x00' + struct.pack('<H', var + 1) + b'\x96\x00' + struct.pack('<H', val + 1) + b'\x1d'
        hits = [m.start() for m in re.finditer(re.escape(pat), d[:f.trans])]
        if not hits:
            continue
        off = f.strsize + len(strings)
        strings += newtext.encode() + b'\0'
        for h in hits:
            struct.pack_into('<H', out, h + 6, off)
        labels[old] = len(hits)
    if f.strsize + len(strings) > 0xffff:
        raise ValueError('string table past 16-bit offsets')
    struct.pack_into('<H', out, 0x54, f.ntrans + len(new))
    struct.pack_into('<I', out, 0x58, f.strsize + len(strings))
    body = bytes(out[:f.blend]) + b''.join(new) + bytes(out[f.blend:]) + strings
    FLP(body)  # the result must parse
    report = {'symbols': len(symbols), 'letters': ''.join(sorted(set(v[0] for v in symbols.values()))),
              'quad part': qpart, 'key frames': drawn, 'transforms': len(new), 'labels': labels,
              'growth': len(body) - len(d)}
    return body, sorted(set(v[0] for v in symbols.values())), report


def apply(wad, verbose=False):
    """the WAD (R_PERMA / R_SHELLA) with Switch button icons; other WADs come back unchanged"""
    chunks = wad_chunks(wad)
    fi = next((i for i, c in enumerate(chunks) if c[1] == 1 and c[3] > 4 and c[4].startswith('FLP_')
               and U32(wad, c[0] + 32) == 0x1b), None)
    if fi is None:
        return wad
    fpos, _, fflags, fsize, fname = chunks[fi]
    # the Flash chunk's mesh: the last MDL_<x>_0 (server 0x1000f) before it, the GroupStart in front of its MDL
    mi = max(i for i in range(fi) if chunks[i][1] == 1 and chunks[i][3] > 4 and U32(wad, chunks[i][0] + 32) == 0x1000f)
    gi = max(i for i in range(mi) if chunks[i][1] == 2)
    mesh = Mesh(wad[chunks[mi][0] + 32:chunks[mi][0] + 32 + chunks[mi][3]])
    # the go<flp> object's group: GroupStart, the object, its references (size 0), GroupEnd
    go = 'go' + fname[4:].lower()
    oi = next(i for i in range(mi, fi) if chunks[i][4] == go and chunks[i][3] > 0)
    ei = next(i for i in range(oi, fi) if chunks[i][1] == 3)
    refs = [c[4] for c in chunks[oi + 1:ei]]
    if any(c[1] != 1 or c[3] != 0 for c in chunks[oi + 1:ei]):
        raise ValueError(f'{go}: unexpected entries in its group')
    letters_all = 'ABXY'
    tex_index = lambda ch: len(refs) - 1 + letters_all.index(ch)  # noqa: E731  (entry 0 = the MDL)
    body, letters, report = patch_flp(wad[fpos + 32:fpos + 32 + fsize], mesh, tex_index)
    # the TXR tail of FLP_HUDA's own 64x64 8-bit textures (TXR_HUDA0xx): no sub-texture name, LOD K -128,
    # LOD multiplier 72.0, flags 0x5d0000 (the same in all 13 of them)
    tail = bytes(24) + struct.pack('<ifI', -128, 72.0, 0x5d0000)
    textures = palette_chunk() + b''.join(texture_chunks(ch, tail) for ch in letters_all)
    new_refs = b''.join(chunk(1, 0, f'TXR_PAD_{ch}', b'') for ch in letters_all)
    gpos, epos = chunks[gi][0], chunks[ei][0]
    fend = fpos + 32 + ((fsize + 15) & ~15)
    out = (wad[:gpos] + textures + wad[gpos:epos] + new_refs + wad[epos:fpos] + chunk(1, fflags, fname, body)
           + wad[fend:])
    wad_chunks(out)  # the result must walk
    if verbose:
        print(f'{fname}: {report}, texture refs {len(refs) - 1}..{len(refs) + 2} in {go}, '
              f'{len(wad)} -> {len(out)} bytes')
    return out


if __name__ == '__main__':
    args = sys.argv[1:]
    if args[:1] == ['--preview']:
        pal = palette()
        tiles = [letter_indices(ch) for ch in 'ABXY']
        w, h = SIZE * 4, SIZE
        rgba = bytearray()
        for y in range(h):
            for x in range(w):
                r, g, b, a = pal[tiles[x // SIZE][y * SIZE + x % SIZE]]
                a = min(255, a * 2)
                rgba += bytes(round(c * a / 255 + 0x60 * (255 - a) / 255) for c in (r, g, b)) + b'\xff'
        png(args[1], w, h, rgba)
    elif len(args) == 2:
        open(args[1], 'wb').write(apply(open(args[0], 'rb').read(), verbose=True))
    else:
        sys.exit(__doc__)

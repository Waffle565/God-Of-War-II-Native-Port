"""gow2-cmp2 / gow2-cmp5: write a copy of a GoW II memory card whose saves (data00..10.bin) start in another level.
Save record (written by 0x26BD98, read by 0x26BE68; docs/pcsx2-compare.md "Other levels by editing the card"):
  0x00 magic 0xCAFEBAD4, 0x04 version, 0x08 / 0x1d two level slots (name[0x14] + flag byte), 0x32 a third name,
  0x46 block A (0xA0, the hero record at EE 0x3357E0: +0 the 4x4 world matrix, translation at +0x30 = save 0x76),
  0xE6 block B (0x410, the camera stack at EE 0x337A48: +4 count, records of 0x80 from +0x10 = save 0xF6:
  camera name[0x18], its WAD name[0x10], camera data from +0x28 = save 0x11e), blocks C..H, then entity states;
  the last u32 is the sum of all other u32 words. Page ECC is recomputed.
usage: python cardlevel.py <in.ps2> <out.ps2> <level> [<camera name> or -] [x,y,z] [--start] [--matrix m0,..,m15] [--cams N]
  --start   put Kratos at the level's start locator: the matrix of the ESC_gostart entity in <LEVEL>.WAD (via toc.py)
  --entity E  with --start: the translation of the level's ESC_go<E> entity instead (the start's rotation; gow2-fullcheck:
            boss arenas, e.g. RHOD10 colsustest)
  --matrix  put Kratos at this 4x4 world matrix (16 floats, e.g. a `[gow2-hero]` line of a GOW_WARP run; gow2-fullcheck)
  --cams N  set the camera stack count (0 = no saved camera)
(x,y,z: the old write of 3 floats at 0x11e, which is the camera record, not Kratos)"""
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mc import MC, files
from ecc import ecc_page

args = [a for a in sys.argv[1:] if not a.startswith('--')]
flags = sys.argv[1:]
src, dst, lvl = args[0:3]
cp = args[3] if len(args) > 3 and args[3] != '-' else None
kpos = [float(x) for x in args[4].split(',')] if len(args) > 4 else None
start = None
if '--start' in flags:
    import toc
    w = toc.read(lvl.upper() + '.WAD')
    o = w.find(b'ESC_gostart\0')
    assert o >= 0, 'no ESC_gostart in ' + lvl
    start = w[o + 0x3c:o + 0x7c]
    if '--entity' in flags:
        ent = flags[flags.index('--entity') + 1]
        args.remove(ent)
        e = w.find(b'ESC_go' + ent.encode() + b'\0')
        assert e >= 0, 'no ESC_go%s in %s' % (ent, lvl)
        start = start[:0x30] + w[e + 0x3c + 0x30:e + 0x3c + 0x3c] + start[0x3c:]
    print('start matrix', ['%.2f' % x for x in struct.unpack('<16f', start)])
if '--matrix' in flags:
    mtx = flags[flags.index('--matrix') + 1]
    args.remove(mtx)
    start = struct.pack('<16f', *[float(x) for x in mtx.split(',')])
cams = int(flags[flags.index('--cams') + 1]) if '--cams' in flags else None
if cams is not None:
    args.remove(str(cams))  # (positional list holds it too)
m = MC(src)
for name, ln, c in files(m):
    if not name.split('/')[1].startswith('data'):
        continue
    v = bytearray(m.readf(c, ln))
    v[0x1d:0x1d + 16] = lvl.encode().ljust(16, b'\0')
    if cp is not None:
        v[0xf6:0xf6 + 24] = cp.encode().ljust(24, b'\0')
    if kpos is not None:  # camera record data, 3 floats at 0x11e (unaligned)
        struct.pack_into('<3f', v, 0x11e, *kpos)
    if start is not None:
        v[0x46:0x86] = start
    if cams is not None:
        struct.pack_into('<I', v, 0xea, cams)
    n = len(v) // 4 - 1
    struct.pack_into('<I', v, len(v) - 4, sum(struct.unpack_from('<%dI' % n, v)) & 0xFFFFFFFF)
    # write back cluster by cluster, page by page
    pos = 0
    for x in m.chain(c):
        for i in range(m.ppc):
            pg = (x + m.alloc) * m.ppc + i
            o = pg * m.raw
            chunk = bytes(v[pos:pos + m.ps]).ljust(m.ps, b'\0') if pos < len(v) else bytes(m.d[o:o + m.ps])
            if pos < len(v):
                m.d[o:o + m.ps] = chunk
                m.d[o + m.ps:o + m.ps + 12] = ecc_page(chunk)
            pos += m.ps
open(dst, 'wb').write(m.d)
print('written', dst)

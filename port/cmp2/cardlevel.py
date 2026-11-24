"""gow2-cmp2: write a copy of a GoW II memory card whose saves (data00..10.bin) start in another level.
The save record holds the level name at 0x1d (e.g. "Rhod10", NUL padded to 16), optional checkpoint name at 0xf6
("RCM_..."), and ends with a checksum = sum of all other little-endian u32 words. Page ECC is recomputed.
usage: python -I cardlevel.py <in.ps2> <out.ps2> <level> [<camera name> or -] [x,y,z]
(0x11e: Kratos position x y z, floats, unaligned)"""
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mc import MC, files
from ecc import ecc_page

src, dst, lvl = sys.argv[1:4]
cp = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] != '-' else None
kpos = [float(x) for x in sys.argv[5].split(',')] if len(sys.argv) > 5 else None
m = MC(src)
for name, ln, c in files(m):
    if not name.split('/')[1].startswith('data'):
        continue
    v = bytearray(m.readf(c, ln))
    v[0x1d:0x1d + 16] = lvl.encode().ljust(16, b'\0')
    if cp is not None:
        v[0xf6:0xf6 + 24] = cp.encode().ljust(24, b'\0')
    if kpos is not None:  # Kratos position, 3 floats at 0x11e (unaligned)
        struct.pack_into('<3f', v, 0x11e, *kpos)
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

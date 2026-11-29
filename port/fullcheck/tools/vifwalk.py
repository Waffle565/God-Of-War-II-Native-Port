"""gow2-fullcheck4: walk a GOW_VIF_BADDUMP file (header sizeBytes, pos, ntags; ntags*3 u64 DMA tags; the VIF1 stream)
and list the VIF codes from the start, to see where the parse leaves the real codes. usage: vifwalk.py <dump> [from] [n]"""
import struct, sys
b = open(sys.argv[1], 'rb').read()
size, pos, nt = struct.unpack_from('<3I', b, 0)
tags = [struct.unpack_from('<3Q', b, 12 + 24 * i) for i in range(nt)]
d = b[12 + 24 * nt:12 + 24 * nt + size]
print('size', size, 'bad pos', pos, 'tags', nt)
for t in tags[-12:]:
    print('  tag', ' '.join('%016x' % x for x in t))
start = int(sys.argv[2], 0) if len(sys.argv) > 2 else 0
nmax = int(sys.argv[3]) if len(sys.argv) > 3 else 400
p, wl, cl, n = 0, 1, 1, 0
NAMES = {0: 'NOP', 1: 'STCYCL', 2: 'OFFSET', 3: 'BASE', 4: 'ITOP', 5: 'STMOD', 6: 'MSKPATH3', 7: 'MARK', 0x10: 'FLUSHE',
         0x11: 'FLUSH', 0x13: 'FLUSHA', 0x14: 'MSCAL', 0x15: 'MSCALF', 0x17: 'MSCNT', 0x20: 'STMASK', 0x30: 'STROW',
         0x31: 'STCOL', 0x4a: 'MPG', 0x50: 'DIRECT', 0x51: 'DIRECTHL'}
while p + 4 <= size:
    w, = struct.unpack_from('<I', d, p)
    imm, num, cmd = w & 0xFFFF, (w >> 16) & 0xFF, (w >> 24) & 0x7F
    adv = 4
    if cmd == 1: wl, cl = (imm >> 8) & 0xFF, imm & 0xFF
    if cmd == 0x20: adv += 4
    elif cmd in (0x30, 0x31): adv += 16
    elif cmd == 0x4a: adv = ((p + 4 + 7) & ~7) - p + (num or 256) * 8  # 64-bit aligned
    elif cmd in (0x50, 0x51):
        adv = ((p + 4 + 15) & ~15) - p + (imm or 65536) * 16  # the data starts at the next qword
    elif cmd >= 0x60:
        vn, vl = (cmd >> 2) & 3, cmd & 3
        nn = num or 256
        if wl and cl < wl: nn = cl * (nn // wl) + min(nn % wl, cl)
        bits = nn * (32 >> vl) * (vn + 1)
        adv += ((bits + 31) // 32) * 4
    name = NAMES.get(cmd, 'UNPACK v%d-%d%s' % ((cmd >> 2 & 3) + 1, 32 >> (cmd & 3), ' m' if cmd & 0x10 else '') if cmd >= 0x60 else '??%02x' % cmd)
    if p >= start and n < nmax:
        print('%7d %08x %-16s imm=%04x num=%3d adv=%d%s' % (p, w, name, imm, num, adv, '  <-- bad pos' if p == pos else ''))
        n += 1
    if name.startswith('??'):
        if p >= start: print('   stop: unknown code'); break
    p += adv

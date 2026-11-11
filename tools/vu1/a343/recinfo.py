"""gow2-nat2: list GOW_VU1N_RECORD records (entry pc, VI, code hash). usage: recinfo.py <rec> [--dump i out.bin]"""
import struct, sys
RS = 16 + 664 + 32768
def fnv(b, h=1469598103934665603):
    for x in b: h = ((h ^ x) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return h
def recs(path):
    b = open(path, 'rb').read()
    for i in range(len(b) // RS):
        r = b[i*RS:(i+1)*RS]
        st = r[16:16+664]
        vi = struct.unpack_from('<16i', st, 512)
        pc = struct.unpack_from('<I', st, 512+64+16+16)[0]
        yield i, st, vi, pc, r[680:680+16384], r[680+16384:]
if __name__ == '__main__':
    for i, st, vi, pc, code, data in recs(sys.argv[1]):
        if len(sys.argv) > 3 and sys.argv[2] == '--dump' and int(sys.argv[3]) == i:
            open(sys.argv[4], 'wb').write(code); open(sys.argv[4] + '.data', 'wb').write(data)
        print(i, 'pc %04x' % pc, 'fixed %016x' % fnv(code[:0x2828]), 'vi', ' '.join('%x' % (v & 0xffff) for v in vi))

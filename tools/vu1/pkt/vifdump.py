"""gow2-pkt: the VIF1 commands a run of a GOW_VIF1_REC stream (.vifr) received since the previous MSCAL, one line each
(UNPACK: format, NUM, address, flags, first data words). Run numbering as vifr2rec.py (run k = k-th snapshot).
usage: vifdump.py <in.vifr> <run> [run ...]     (VIFR format: tools/vu1/vifr2rec.py)"""
import struct
import sys

FMT = {0x0: 'S-32', 0x1: 'S-16', 0x2: 'S-8', 0x4: 'V2-32', 0x5: 'V2-16', 0x6: 'V2-8', 0x8: 'V3-32', 0x9: 'V3-16',
       0xA: 'V3-8', 0xC: 'V4-32', 0xD: 'V4-16', 0xE: 'V4-8', 0xF: 'V4-5'}
NAMES = {0x00: 'NOP', 0x01: 'STCYCL', 0x02: 'OFFSET', 0x03: 'BASE', 0x04: 'ITOP', 0x05: 'STMOD', 0x06: 'MSKPATH3',
         0x07: 'MARK', 0x10: 'FLUSHE', 0x11: 'FLUSH', 0x13: 'FLUSHA', 0x14: 'MSCAL', 0x15: 'MSCALF', 0x17: 'MSCNT',
         0x20: 'STMASK', 0x30: 'STROW', 0x31: 'STCOL', 0x4A: 'MPG', 0x50: 'DIRECT', 0x51: 'DIRECTHL'}


def commands(stream, cycle):
    """yield (cmd line, size) for whole commands; cycle = [CL | WL << 8] (updated by STCYCL)"""
    pos, n = 0, len(stream)
    while pos + 4 <= n:
        code = struct.unpack_from('<I', stream, pos)[0]
        imm, num, cmd = code & 0xFFFF, (code >> 16) & 0xFF, (code >> 24) & 0x7F
        irq = ' i' if code & 0x80000000 else ''
        if cmd >= 0x60:
            vn, vl = (cmd >> 2) & 3, cmd & 3
            nn = num or 256
            cl, wl = cycle[0] & 0xFF, (cycle[0] >> 8) & 0xFF or 256
            ndata = nn if cl >= wl else (nn // wl) * cl + min(nn % wl, cl)
            bits = 16 if vl == 3 else (32 >> vl) * (vn + 1)
            nbytes = (ndata * bits + 31) // 32 * 4
            if pos + 4 + nbytes > n:
                return
            words = struct.unpack_from('<%dI' % min(8, nbytes // 4), stream, pos + 4)
            yield ('UNPACK %-5s num %3d addr %4d%s%s%s%s  %s' % (
                FMT.get(cmd & 0xF, '?%x' % (cmd & 0xF)), nn, imm & 0x3FF, ' +TOPS' if imm & 0x8000 else '',
                ' usn' if imm & 0x4000 else '', ' MASK' if cmd & 0x10 else '', irq,
                ' '.join('%08x' % w for w in words)), 4 + nbytes)
            pos += 4 + nbytes
            continue
        size = 4
        extra = ''
        if cmd == 0x01:
            cycle[0] = imm
            extra = 'CL %d WL %d' % (imm & 0xFF, imm >> 8)
        elif cmd == 0x20:
            if pos + 8 > n:
                return
            extra = '%08x' % struct.unpack_from('<I', stream, pos + 4)[0]
            size = 8
        elif cmd in (0x30, 0x31):
            size = 20
            if pos + 20 <= n:
                extra = ' '.join('%08x' % w for w in struct.unpack_from('<4I', stream, pos + 4))
        elif cmd == 0x4A:
            size = 4 + (num or 256) * 8
        elif cmd in (0x50, 0x51):
            size = 4 + (imm or 65536) * 16
        else:
            extra = 'imm %d' % imm
        if pos + size > n:
            return
        yield ('%s %s%s' % (NAMES.get(cmd, '?%02x' % cmd), extra, irq), size)
        pos += size


def main():
    src = sys.argv[1]
    want = set(int(x) for x in sys.argv[2:])
    f = open(src, 'rb')
    magic, ver, S, R = struct.unpack('<4I', f.read(16))
    stream = bytearray()
    run = 0
    cycle = [0]
    lines = []
    started = False
    while True:
        h = f.read(8)
        if len(h) < 8:
            break
        kind, nb = struct.unpack('<II', h)
        payload = f.read(nb)
        if kind == 1:
            stream += payload
            if started:
                used = 0
                for line, size in commands(stream, cycle):
                    lines.append(line)
                    used += size
                del stream[:used]
        elif kind == 2:
            startPC, top, itop, _ = struct.unpack_from('<4I', payload, 0)
            vr = struct.unpack_from('<23I', payload, 16 + S)
            if run in want:
                print('== run %d pc %x top %d itop %d (cycle %x mode %d)' % (run, startPC, top, itop, vr[4], vr[5]))
                for line in lines:
                    print('  ' + line)
            if not started:
                stream.clear()
                started = True
            cycle[0] = vr[4]
            lines = []
            run += 1
            if want and run > max(want):
                break


main()

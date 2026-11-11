"""VIFR (GOW_VIF1_REC) -> Vu1nRecord file (.rec) + per-run VIF write masks (.mask, 2048 bytes per run: bit b = data
byte b written by the VIF since the previous run, from a parse of the recorded stream; the interpreter's quirks: V1
broadcasts, V2 writes XYXY, V3 keeps W, fill cycles write ROW) + .info (per run: pc, unpacks, qwords).
Used by tools/vu1/harness/parsim.sh (docs/vu1.md "Two VU1 workers").
usage: vifr2rec.py <in.vifr> <out prefix>"""
import struct
import sys

src, out = sys.argv[1], sys.argv[2]
f = open(src, 'rb')
magic, ver, S, R = struct.unpack('<4I', f.read(16))
assert magic == 0x52464956 and ver == 1, hex(magic)
REC_PAD = (-(16 + S + 32768)) % 8
fr = open(out + '.rec', 'wb')
fm = open(out + '.mask', 'wb')
info = open(out + '.info', 'w')

stream = bytearray()  # VIF bytes not yet parsed
regs = None  # dict: cycle, mode, mask, base, ofst, tops, dbf
mask = bytearray(2048)
st_unpack = st_qw = 0
pending = None  # partially parsed command (needs more bytes)
nruns = 0
desync = 0


def setbits(qw, comps):
    q = qw & 1023
    for c in comps:
        b = q * 16 + c * 4
        for i in range(4):
            mask[(b + i) >> 3] |= 1 << ((b + i) & 7)


def parse():
    """parse as many whole commands of `stream` as possible; returns bytes consumed"""
    global st_unpack, st_qw
    pos = 0
    n = len(stream)
    while pos + 4 <= n:
        code = struct.unpack_from('<I', stream, pos)[0]
        imm = code & 0xFFFF
        num = (code >> 16) & 0xFF
        cmd = (code >> 24) & 0x7F
        if cmd >= 0x60:
            vn = (cmd >> 2) & 3
            vl = cmd & 3
            m = (cmd & 0x10) != 0
            nn = num or 256
            cl = regs['cycle'] & 0xFF
            wl = (regs['cycle'] >> 8) & 0xFF
            if wl == 0:
                wl = 256
            if cl >= wl:
                ndata = nn
            else:
                ndata = (nn // wl) * cl + min(nn % wl, cl)
            if vl == 3:
                bits = 16
            else:
                bits = (32 >> vl) * (vn + 1)
            nbytes = (ndata * bits + 31) // 32 * 4
            if pos + 4 + nbytes > n:
                break
            addr = imm & 0x3FF
            if imm & 0x8000:
                addr += regs['tops']
            ncomp = 4 if vl == 3 else vn + 1
            for i in range(nn):
                if cl >= wl:
                    qa = addr + (i // wl) * cl + (i % wl)
                    fromdata = True
                else:
                    qa = addr + i
                    fromdata = (i % wl) < cl
                row = min(i % wl, 3)
                comps = []
                for c in range(4):
                    mk = (regs['mask'] >> ((row * 4 + c) * 2)) & 3 if m else 0
                    if mk == 3:
                        continue  # write protected
                    # the interpreter: V1 broadcasts, V2 writes XYXY, V3 keeps W (adds ROW in the offset modes),
                    # fill cycles write ROW
                    if vn == 2 and vl != 3 and c == 3 and fromdata and mk == 0 and regs['mode'] not in (1, 2):
                        continue
                    comps.append(c)
                setbits(qa, comps)
            st_unpack += 1
            st_qw += nn
            pos += 4 + nbytes
            continue
        size = 4
        if cmd == 0x01:
            regs['cycle'] = imm
        elif cmd == 0x02:
            regs['ofst'] = imm & 0x3FF
            regs['dbf'] = 0
            regs['tops'] = regs['base']
        elif cmd == 0x03:
            regs['base'] = imm & 0x3FF
        elif cmd == 0x05:
            regs['mode'] = imm & 3
        elif cmd in (0x14, 0x15, 0x17):
            if regs['dbf']:
                regs['tops'] = regs['base']
            else:
                regs['tops'] = (regs['base'] + regs['ofst']) & 0x3FF
            regs['dbf'] ^= 1
        elif cmd == 0x20:
            if pos + 8 > n:
                break
            regs['mask'] = struct.unpack_from('<I', stream, pos + 4)[0]
            size = 8
        elif cmd in (0x30, 0x31):
            size = 20
        elif cmd == 0x4A:
            size = 4 + (num or 256) * 8
        elif cmd in (0x50, 0x51):
            size = 4 + (imm or 65536) * 16
        if pos + size > n:
            break
        pos += size
    return pos


while True:
    h = f.read(8)
    if len(h) < 8:
        break
    kind, nb = struct.unpack('<II', h)
    payload = f.read(nb)
    if kind == 1:
        stream += payload
        if regs is not None:
            used = parse()
            del stream[:used]
    elif kind == 2:
        startPC, top, itop, _ = struct.unpack_from('<4I', payload, 0)
        state = payload[16:16 + S]
        vr = struct.unpack_from('<23I', payload, 16 + S)
        code = payload[16 + S + R:16 + S + R + 16384]
        data = payload[16 + S + R + 16384:16 + S + R + 32768]
        if regs is None:
            # VIFRegisters after the MSCAL: stat cycle mode ... (layout in ps2_memory.h)
            regs = dict(cycle=vr[4], mode=vr[5], mask=vr[7], base=vr[10], ofst=vr[11], tops=vr[12],
                        dbf=(vr[0] >> 7) & 1)
            stream.clear()
        else:
            # consistency: the parser's TOPS / DBF against the recorded registers
            if regs['tops'] != vr[12] or regs['dbf'] != ((vr[0] >> 7) & 1):
                desync += 1
                regs.update(tops=vr[12], dbf=(vr[0] >> 7) & 1)
            regs.update(cycle=vr[4], mode=vr[5], mask=vr[7], base=vr[10], ofst=vr[11])
        fr.write(struct.pack('<IIQ', 0x4E315556, 65536, 0) + state + code + data + b'\0' * REC_PAD)
        fm.write(mask)
        info.write('%d %x top=%d itop=%d leftover=%d unpacks=%d qw=%d\n' % (nruns, startPC, top, itop, len(stream),
                                                                           st_unpack, st_qw))
        mask = bytearray(2048)
        st_unpack = st_qw = 0
        nruns += 1
print('runs', nruns, 'tops/dbf desync', desync)

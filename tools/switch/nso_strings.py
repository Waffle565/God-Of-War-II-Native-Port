# Count string literals in a Switch NSO (exefs main): decompresses the LZ4 .text / .rodata / .data segments, prints
# the hits per segment. Used by docs/frozen-source-audit.md to check what an installed package really contains.
# usage: python -I tools/switch/nso_strings.py <exefs/main> "<string>" ...
import struct, sys
def lz4_block(src, out_size):
    dst = bytearray(); i = 0; n = len(src)
    while i < n:
        tok = src[i]; i += 1
        lit = tok >> 4
        if lit == 15:
            while True:
                b = src[i]; i += 1; lit += b
                if b != 255: break
        dst += src[i:i+lit]; i += lit
        if i >= n: break
        off = src[i] | (src[i+1] << 8); i += 2
        ml = tok & 15
        if ml == 15:
            while True:
                b = src[i]; i += 1; ml += b
                if b != 255: break
        ml += 4
        start = len(dst) - off
        for k in range(ml): dst.append(dst[start + k])
    assert len(dst) == out_size, (len(dst), out_size)
    return bytes(dst)
def segments(path):
    d = open(path, 'rb').read()
    assert d[:4] == b'NSO0'
    flags = struct.unpack_from('<I', d, 0xC)[0]
    segs = []
    for s in range(3):
        foff, moff, size = struct.unpack_from('<III', d, 0x10 + s * 0x10)
        csize = struct.unpack_from('<I', d, 0x60 + s * 4)[0]
        raw = d[foff:foff + csize]
        segs.append(lz4_block(raw, size) if flags & (1 << s) else raw[:size])
    return segs
if __name__ == '__main__':
    text, ro, data = segments(sys.argv[1])
    for s in sys.argv[2:]:
        print(f"{s!r:40} ro={ro.count(s.encode())} data={data.count(s.encode())}")

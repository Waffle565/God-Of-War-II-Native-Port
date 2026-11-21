"""export table of an IRX: ordinal -> offset. usage: irxexp.py IRX"""
import struct, sys
m = open(sys.argv[1], 'rb').read()
shoff = struct.unpack_from('<I', m, 32)[0]; shnum = struct.unpack_from('<H', m, 48)[0]
shstr = struct.unpack_from('<H', m, 50)[0]
so = struct.unpack_from('<10I', m, shoff + shstr * 40)[4]
img = bytearray(0x40000)
for i in range(shnum):
    n, t, f, a, o, s = struct.unpack_from('<6I', m, shoff + i * 40)
    if t == 1 and s: img[a:a + s] = m[o:o + s]
w = lambda o: struct.unpack_from('<I', img, o)[0]
for off in range(0, len(img) - 32, 4):
    if w(off) == 0x41C00000:
        name = img[off + 12:off + 20].split(b'\0')[0]
        if not name.isalnum(): continue
        q = off + 20; k = 0
        while w(q):
            print('%s:%d %x' % (name.decode(), k, w(q))); q += 4; k += 1

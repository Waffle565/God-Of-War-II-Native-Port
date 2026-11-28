"""fullcheck: disassemble SCUS_974.81 (capstone, MIPS64 LE, R5900 subset). usage: dis.py <hex addr> [count] [hex end]"""
import os, struct, sys
import capstone
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..')
d = open(os.path.join(R, 'disc', 'SCUS_974.81'), 'rb').read()
phoff, = struct.unpack_from('<I', d, 0x1c); phn, = struct.unpack_from('<H', d, 0x2c)
segs = [struct.unpack_from('<6I', d, phoff + 32 * i) for i in range(phn)]
def v2o(a):
    for t, off, va, pa, fs, ms in segs:
        if t == 1 and va <= a < va + fs: return off + a - va
md = capstone.Cs(capstone.CS_ARCH_MIPS, capstone.CS_MODE_MIPS64 + capstone.CS_MODE_LITTLE_ENDIAN)
a = int(sys.argv[1], 16); n = int(sys.argv[2]) if len(sys.argv) > 2 else 40
o = v2o(a)
for i in range(n):
    w = d[o + 4 * i:o + 4 * i + 4]
    ins = list(md.disasm(w, a + 4 * i))
    print('%x: %08x  %s' % (a + 4 * i, struct.unpack('<I', w)[0], (ins[0].mnemonic + ' ' + ins[0].op_str) if ins else '?'))

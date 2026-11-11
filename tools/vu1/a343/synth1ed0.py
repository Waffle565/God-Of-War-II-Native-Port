"""gow2-nat2: synthetic particle-program records for the builder 0x1ed0 (GoW II constants, not in the recordings): every
record whose set-up word 22.y (XTOP + 22, lane y) is 0x1d08/8 (strip of quads) gets 0x1ed0/8 (strip along two axes)
instead; the exact engine is the oracle (GOW_VU1N_REPLAY_FAMS compares family and engine on the same input).
usage: synth1ed0.py <in.rec> <out.rec>"""
import struct, sys
RS = 16 + 664 + 32768
b = bytearray(open(sys.argv[1], 'rb').read())
n = 0
for i in range(len(b) // RS):
    o = i * RS
    top = struct.unpack_from('<I', b, o + 16 + 640)[0]
    a = o + 680 + 16384 + ((top + 22) * 16 + 4) % 16384
    if struct.unpack_from('<H', b, a)[0] == 0x1d08 // 8:
        struct.pack_into('<H', b, a, 0x1ed0 // 8); n += 1
open(sys.argv[2], 'wb').write(b)
print(n, 'of', len(b) // RS, 'records changed')

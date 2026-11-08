"""Inspect a GOW_VIF_BADDUMP file: the VIF1 chain's tags, which tag the bad VIFcode lies in, the words around it.
usage: python -I tools/vifbad.py port/vifbad.bin [tte=1]"""
import struct, sys
d = open(sys.argv[1], 'rb').read()
tte = int(sys.argv[2]) if len(sys.argv) > 2 else 1
size, pos, ntags = struct.unpack_from('<3I', d, 0)
tags = [struct.unpack_from('<3Q', d, 12 + 24 * i) for i in range(ntags)]
data = d[12 + 24 * ntags:]
ids = ['refe', 'cnt', 'next', 'ref', 'refs', 'call', 'ret', 'end']
off = 0
bad = pos - 4
print(f'size={size} pos={pos} tags={ntags}')
for i, (addr, tag, upper) in enumerate(tags):
    qwc = tag & 0xFFFF; tid = (tag >> 28) & 7; irq = (tag >> 31) & 1; a = (tag >> 32) & 0x7FFFFFFF
    start = off
    off += (8 if tte else 0) + qwc * 16
    if start - 2000 <= bad < off + 64 or i < 3 or i >= ntags - 2:
        print(f'#{i} @{addr:08x} {ids[tid]} qwc={qwc} irq={irq} addr={a:08x} vif={upper & 0xFFFFFFFF:08x},{upper >> 32:08x} bytes {start}..{off}' + ('  <== bad' if start <= bad < off else ''))
print(f'total bytes {off} (dump {len(data)})')
for p in range(max(0, bad - 64), bad + 32, 16):
    print(f'{p:8d}: ' + ' '.join(f'{w:08x}' for w in struct.unpack_from('<4I', data, p)))

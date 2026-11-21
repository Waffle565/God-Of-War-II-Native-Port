import struct,sys
d=open('disc/SCUS_974.81','rb').read()
phoff=struct.unpack_from('<I',d,0x1c)[0];n=struct.unpack_from('<H',d,0x2c)[0]
segs=[struct.unpack_from('<8I',d,phoff+32*i) for i in range(n)]
def off(a):
  for t,o,va,pa,fs,ms,fl,al in segs:
    if va<=a<va+fs: return o+a-va
for x in sys.argv[1:]:
  a=int(x,16); o=off(a); s=d[o:o+48].split(b'\0')[0]
  print(hex(a), s)

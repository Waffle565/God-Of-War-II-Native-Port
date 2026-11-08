import struct,sys,hashlib
d=open(sys.argv[1],'rb').read()
e=struct.unpack_from('<16sHHIIIIIHHHHHH',d,0); shoff,shnum,shstr=e[6],e[12],e[13]
sh=[struct.unpack_from('<10I',d,shoff+i*40) for i in range(shnum)]
so=sh[shstr][4]
for s in sh:
    n=d[so+s[0]:d.index(b'\0',so+s[0])].decode()
    if n.startswith('.DVP.overlay'): print(n, s[1], hex(s[3]), hex(s[4]), hex(s[5]), hashlib.md5(d[s[4]:s[4]+s[5]]).hexdigest()[:8])

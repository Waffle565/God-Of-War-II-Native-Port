import struct,sys,re,collections
d=open(sys.argv[1],'rb').read()
e=struct.unpack_from('<16sHHIIIIIHHHHHH',d,0)
entry,phoff,shoff=e[4],e[5],e[6]; phnum,shnum,shstr=e[11],e[12],e[13]
print('size',len(d),'entry',hex(entry),'phnum',phnum,'shnum',shnum)
for i in range(phnum):
    p=struct.unpack_from('<8I',d,phoff+i*32); print(' PH type',p[0],'off',hex(p[1]),'vaddr',hex(p[2]),'filesz',hex(p[4]),'memsz',hex(p[5]),'flags',p[6])
sh=[struct.unpack_from('<10I',d,shoff+i*40) for i in range(shnum)]
so=sh[shstr][4]
nm=lambda o:d[so+o:d.index(b'\0',so+o)].decode()
ov=0
for s in sh:
    n=nm(s[0])
    if n.startswith('.DVP.overlay'): ov+=1; continue
    print(' SEC %-20s type %d flags %x addr %x size %x'%(n,s[1],s[2],s[3],s[5]))
print(' DVP overlays',ov, 'symtab' , any(s[1]==2 for s in sh))
strs=set(m.group().decode() for m in re.finditer(rb'[\x20-\x7e]{6,}',d))
for k in ['PsIIlib','Library','Version','989','sce','.IRX','.irx','cdrom0','host0','.WAD','.TOC','Copyright','SDK','build','Build','2005','2006','2004','.cpp','.c:']:
    pass
for s in sorted(strs):
    if re.search(r'PsII|Ver |version|989|IRX|irx|cdrom0|host|\.cpp|\.c\b|2004|2005|2006|2007|Build|SMPD|ERROR|assert',s,re.I): print('  S',s[:110])

# listing of a GoW II (mod) or GoW1 (mod1) IRX image, lui pairs resolved: irxl.py snd|smpd[1] <start hex> <count>
# listing of a GoW II / GoW1 module image (unrelocated ELF image) with lui pairs resolved; usage irxl.py mod start count
import capstone,sys,struct,irximg
k=sys.argv[1]; which=1
if k.endswith('1'): k=k[:-1]; which=0
img,secs=irximg.image(irximg.P[k][which])
s=int(sys.argv[2],16); n=int(sys.argv[3])
md=capstone.Cs(capstone.CS_ARCH_MIPS, capstone.CS_MODE_MIPS32|capstone.CS_MODE_LITTLE_ENDIAN)
hi={}
w=lambda o: struct.unpack_from('<I',img,o)[0]
names={}
for off in range(0, secs['.text'][3]-24, 4):
    if w(off)==0x41E00000:
        lib=img[off+12:off+20].split(b'\0')[0].decode(); q=off+20
        while w(q) or w(q+4): names[q]='%s:%d'%(lib,w(q+4)&0xFFFF); q+=8
for i in md.disasm(img[s:s+4*n],s):
    c=''
    if i.mnemonic=='jal': c=names.get(int(i.op_str,16),'')
    elif i.mnemonic=='lui':
        r,v=i.op_str.split(', '); hi[r]=int(v,0)<<16
    else:
        ops=i.op_str.replace('(',', ').replace(')','').split(', ')
        if i.mnemonic in('addiu','ori') and len(ops)==3 and ops[1] in hi:
            v=int(ops[2],0); v=v-0x10000 if (i.mnemonic=='addiu' and v>=0x8000) else v; c='=%x'%((hi[ops[1]]+v)&0xffffffff)
        elif i.mnemonic in('lw','sw','lh','lhu','lb','lbu','sh','sb') and len(ops)==3 and ops[2] in hi:
            v=int(ops[1] or '0',0); v=v-0x10000 if v>=0x8000 else v; c='=%x'%((hi[ops[2]]+v)&0xffffffff)
    print('%05x: %-7s %s%s'%(i.address,i.mnemonic,i.op_str,('  ; '+c) if c else ''))

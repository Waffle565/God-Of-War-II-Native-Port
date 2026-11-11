"""GoW1 -> GoW II IRX images for the offset remap (docs/iop-native.md "989snd / SMPD native pieces")."""
import struct
def image(path):
    m=open(path,'rb').read()
    shoff=struct.unpack_from('<I',m,32)[0]; shnum=struct.unpack_from('<H',m,48)[0]; shstr=struct.unpack_from('<H',m,50)[0]
    so=struct.unpack_from('<10I',m,shoff+shstr*40)[4]; secs={}
    for i in range(shnum):
        n,t,f,a,o,s=struct.unpack_from('<6I',m,shoff+i*40)
        secs[m[so+n:m.index(b'\0',so+n)].decode()]=(t,a,o,s)
    img=bytearray(max(a+s for t,a,o,s in secs.values()))
    for name,(t,a,o,s) in secs.items():
        if t==1 and s: img[a:a+s]=m[o:o+s]
    return bytes(img),secs
import os
_G2 = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
_G1 = os.path.join(os.path.dirname(_G2), 'God Of War')
# GoW1 image, GoW II image (disc IRX, unrelocated). Note: GoW1 loads another SMPD than its disc SMPD_IOP.IRX
# (port/iop_mods/smpd_iop_irx.bin, text 0x7710): for SMPD use the relocated .bin images, not these.
P = {'snd': (os.path.join(_G1, 'disc', '989NOMID.IRX'), os.path.join(_G2, 'disc', '989NOMID.IRX')),
     'smpd': (os.path.join(_G1, 'disc', 'SMPD_IOP.IRX'), os.path.join(_G2, 'disc', 'SMPD.IRX'))}
def relocs(path):
    m=open(path,'rb').read()
    shoff=struct.unpack_from('<I',m,32)[0]; shnum=struct.unpack_from('<H',m,48)[0]; shstr=struct.unpack_from('<H',m,50)[0]
    so=struct.unpack_from('<10I',m,shoff+shstr*40)[4]; r={}
    for i in range(shnum):
        n,t,f,a,o,s=struct.unpack_from('<6I',m,shoff+i*40)
        nm=m[so+n:m.index(b'\0',so+n)].decode()
        if t==9:
            for k in range(0,s,8):
                off,info=struct.unpack_from('<II',m,o+k); r[off]=info&0xff
    return r

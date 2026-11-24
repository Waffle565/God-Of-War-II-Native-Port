import struct,sys
class MC:
    def __init__(s,path):
        s.d=bytearray(open(path,'rb').read()); d=s.d
        s.ps,s.ppc=struct.unpack_from('<HH',d,0x28); s.raw=s.ps+16
        s.alloc=struct.unpack_from('<I',d,0x34)[0]; s.root=struct.unpack_from('<I',d,0x3c)[0]
        s.ifc=struct.unpack_from('<32I',d,0x50)
        s.cs=s.ps*s.ppc
    def page_off(s,p): return p*s.raw
    def rclu(s,c):
        return b''.join(bytes(s.d[s.page_off(c*s.ppc+i):s.page_off(c*s.ppc+i)+s.ps]) for i in range(s.ppc))
    def fat(s,n):
        per=s.cs//4
        ind=struct.unpack_from('<%dI'%per,s.rclu(s.ifc[n//per//per]))[(n//per)%per]
        return struct.unpack_from('<%dI'%per,s.rclu(ind))[n%per]
    def chain(s,c):
        out=[]
        while True:
            out.append(c); f=s.fat(c)
            if f==0xFFFFFFFF or not f&0x80000000: break
            c=f&0x7FFFFFFF
        return out
    def readf(s,c,ln):
        b=b''.join(s.rclu(x+s.alloc) for x in s.chain(c)); return b[:ln]
    def ents(s,c,ln):
        b=s.readf(c,ln*512)
        for i in range(ln):
            e=b[i*512:(i+1)*512]; mode,_,length=struct.unpack_from('<HHI',e,0); clu=struct.unpack_from('<I',e,0x10)[0]
            name=e[0x40:0x60].split(b'\0')[0].decode('latin1')
            yield mode,length,clu,name
    def locs(s,c):  # (raw file offsets of each cluster)
        return [ (x+s.alloc)*s.ppc for x in s.chain(c)]
def files(m):
    root=list(m.ents(m.root,2)); r=next(m.ents(m.root,1)); 
    _,ln,_,_=r
    for mode,length,clu,name in m.ents(m.root,ln):
        if name in('.','..'): continue
        if mode&0x20:
            for mo,l2,c2,n2 in m.ents(clu,length):
                if n2 not in('.','..'): yield name+'/'+n2,l2,c2
if __name__=='__main__':
    m=MC(sys.argv[1])
    for n,l,c in files(m): print(n,l,c)

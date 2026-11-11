"""Remap GoW1 989NOMID module offsets to GoW II: cmap(off) (code, strict alignment), dmap(off) (data / bss, from the
lui/lo pairs of aligned instructions), m(off). Run strict.py snd first. As a script: remap.py <in.cpp> <out.cpp>
<comma-separated code offsets> rewrites those code offsets and every data offset 0x1d300..0x27000 (review the result:
constants that are not offsets must be excluded, see the stoplist used in docs/iop-native.md)."""
import re,sys,pickle,struct,bisect,irximg
ops=pickle.load(open('strict_snd.pkl','rb'))
def cmap(off):
    w=off//4
    for t,i1,i2,j1,j2 in ops:
        if i1<=w<i2:
            if t=='equal': return (j1+w-i1)*4+(off&3)
            return None
    return None
# data map: GoW1 image vs GoW II image, references from relocated lo instructions in aligned code
p1,p2=irximg.P['snd']; a,_=irximg.image(p1); b,_=irximg.image(p2); r1=irximg.relocs(p1); r2=irximg.relocs(p2)
A=lambda o: struct.unpack_from('<I',a,o)[0]; B=lambda o: struct.unpack_from('<I',b,o)[0]
def resolve(img,rel,W):
    # HI16 followed by LO16 pairs: track last hi per register
    hi={}; out={}
    for off in sorted(rel):
        t=rel[off]
        if off+4>0x1d35c: continue
        w=W(off)
        if t==5: hi[(w>>16)&31]=(w&0xffff)<<16
        elif t==6:
            rs=(w>>21)&31; imm=w&0xffff; imm=imm-0x10000 if imm&0x8000 and (w>>26)!=0xd else imm
            if rs in hi: out[off]=(hi[rs]+imm)&0xffffffff
    return out
ra=resolve(a,r1,A); rb=resolve(b,r2,B)
pairs={}
for t,i1,i2,j1,j2 in ops:
    if t!='equal': continue
    for k in range(i2-i1):
        x=ra.get((i1+k)*4); y=rb.get((j1+k)*4)
        if x is not None and y is not None: pairs.setdefault(x,set()).add(y)
ks=sorted(pairs)
def dmap(x):
    if x in pairs and len(pairs[x])==1: return next(iter(pairs[x]))
    i=bisect.bisect_left(ks,x)
    lo=ks[i-1] if i>0 else None; hi=ks[i] if i<len(ks) else None
    dl=next(iter(pairs[lo]))-lo if lo is not None and len(pairs[lo])==1 else None
    dh=next(iter(pairs[hi]))-hi if hi is not None and len(pairs[hi])==1 else None
    if dl is not None and dl==dh: return x+dl
    return None
def m(x):
    if x<0x1d300: return cmap(x)
    return dmap(x)
if __name__=='__main__':
    src=open(sys.argv[1],encoding='utf-8').read()
    code=set(int(v,16) for v in sys.argv[3].split(',')) if len(sys.argv)>3 else set()
    bad=[]
    def rep(mo):
        v=int(mo.group(1),16)
        if v in code or v>=0x1d300 and v<0x27000:
            y=m(v)
            if y is None: bad.append(hex(v)); return mo.group(0)
            s='%x'%y
            return '0x'+s.rjust(len(mo.group(1)),'0')+mo.group(2)
        return mo.group(0)
    out=re.sub(r'0x([0-9a-fA-F]+)(u?)',rep,src)
    open(sys.argv[2],'w',encoding='utf-8',newline='').write(out)
    print('unmapped',sorted(set(bad)))

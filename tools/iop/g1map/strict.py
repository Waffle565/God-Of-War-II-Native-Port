"""Instruction alignment GoW1 -> GoW II with relocated fields masked (.rel.text); prints the differing ranges and
writes strict_<mod>.pkl (used by remap.py). usage: python strict.py snd"""
import irximg,struct,difflib,sys
k=sys.argv[1]
p1,p2=irximg.P[k]
a,_=irximg.image(p1); b,sb=irximg.image(p2)
r1=irximg.relocs(p1); r2=irximg.relocs(p2)
A=[struct.unpack_from('<I',a,i)[0] for i in range(0,len(a)//4*4,4)]
B=[struct.unpack_from('<I',b,i)[0] for i in range(0,len(b)//4*4,4)]
def norm(w,off,r):
    t=r.get(off)
    if t==4: return w&0xfc000000
    if t in (5,6): return w&0xffff0000
    if t==2: return 0
    return w
NA=[norm(w,i*4,r1) for i,w in enumerate(A)]; NB=[norm(w,i*4,r2) for i,w in enumerate(B)]
sm=difflib.SequenceMatcher(None,NA,NB,autojunk=False)
eq=0;ops=sm.get_opcodes()
import pickle; pickle.dump(ops,open('strict_%s.pkl'%k,'wb'))
for tag,i1,i2,j1,j2 in ops:
    if tag=='equal': eq+=i2-i1
    elif i1*4 < 0x1d300 if k=='snd' else i1*4<0x7f00: print(tag,hex(i1*4),hex(i2*4),hex(j1*4),hex(j2*4))
print('equal',eq,len(A),len(B))

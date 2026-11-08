# match GoW1 USA named functions (recomp.toml name@addr) into GoW2 by masked byte signatures
import re,struct,sys,csv,collections
g1=open(sys.argv[1],'rb').read(); g2=open(sys.argv[2],'rb').read(); toml=open(sys.argv[3]).read()
fm={int(r['Start'],16):int(r['End'],16) for r in csv.DictReader(open(sys.argv[4]))}
B=0xFF000
IMM={0x0F,0x09,0x0D,0x0C,0x0B,0x0A,0x19,0x23,0x2B,0x1E,0x1F,0x20,0x24,0x21,0x25,0x28,0x29,0x37,0x3F,0x31,0x39,0x27}
def mask(w):
    op=w>>26
    if op in (2,3): return w&0xFC000000
    if op in IMM: return w&0xFFFF0000
    return w
def words(d,a,n): return [mask(struct.unpack_from('<I',d,a-B+4*i)[0]) for i in range(n)]
T2=(0x100000,0x2D7724)
K=12
idx=collections.defaultdict(list)
w2=[mask(struct.unpack_from('<I',g2,a-B)[0]) for a in range(T2[0],T2[1],4)]
for i in range(len(w2)-K): idx[tuple(w2[i:i+K])].append(T2[0]+4*i)
names=sorted(set(re.findall(r'"([^"@]+)@0x([0-9A-Fa-f]{8})"',toml)),key=lambda x:x[1])
ok=amb=miss=0; out=[]
for n,a in names:
    a=int(a,16); e=fm.get(a,a+64); ln=max(2,min((e-a)//4,64))
    k=min(K,ln)
    sig=words(g1,a,ln)
    if k<K:
        cands=[T2[0]+4*i for i in range(len(w2)-k) if w2[i:i+k]==sig[:k]]
    else: cands=idx.get(tuple(sig[:K]),[])
    cands=[c for c in cands if words(g2,c,ln)==sig] or cands
    if len(cands)==1: ok+=1; out.append(f'{n},0x{a:08X},0x{cands[0]:08X},exact' if words(g2,cands[0],ln)==sig else f'{n},0x{a:08X},0x{cands[0]:08X},prefix')
    elif cands: amb+=1; out.append(f'{n},0x{a:08X},,ambiguous:{len(cands)}')
    else: miss+=1; out.append(f'{n},0x{a:08X},,missing')
open(sys.argv[5],'w').write('name,gow1_usa,gow2_usa,match\n'+'\n'.join(out)+'\n')
print('names',len(names),'unique',ok,'ambiguous',amb,'missing',miss)

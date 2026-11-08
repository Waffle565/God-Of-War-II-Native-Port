import sys,csv,struct,collections
exec(open(sys.argv[5]).read().split('T2=')[0].split('names=')[0].replace("toml=open(sys.argv[3]).read()","").replace("g2=open(sys.argv[2],'rb').read();","g2=open(sys.argv[2],'rb').read()"))
T2=(0x100000,0x2D7724); K=12
w2=[mask(struct.unpack_from('<I',g2,a-B)[0]) for a in range(T2[0],T2[1],4)]
idx=collections.defaultdict(list)
for i in range(len(w2)-K): idx[tuple(w2[i:i+K])].append(T2[0]+4*i)
bins=collections.Counter(); bytes_=collections.Counter()
for a,e in fm.items():
    ln=(e-a)//4
    if ln<K: bins['short']+=1; continue
    sig=words(g1,a,ln); c=[x for x in idx.get(tuple(sig[:K]),[]) if words(g2,x,ln)==sig]
    k='exact' if len(c)==1 else ('multi' if c else 'none')
    if a<0x262000: r='game' 
    else: r='sdk'
    bins[r+'_'+k]+=1; bytes_[r+'_'+k]+=e-a
print(sorted(bins.items())); print(sorted(bytes_.items()))

import re,sys,collections
f=sys.argv[1]; B=int(sys.argv[2]) if len(sys.argv)>2 else 1024
L=[l for l in open(f) if re.match(r'\s*\d+\s+[\d.]+\s+[0-9a-f]+\s',l)]
a0=int(L[0].split()[2],16); b=collections.Counter(); tot=0; sp=collections.Counter(); bl=collections.Counter()
for l in L:
    q=l.split(None,3); n=int(q[0]); a=int(q[2],16); k=(a-a0)//B; b[k]+=n; tot+=n
    if '[sp' in q[3]: sp[k]+=n
    if re.match(r'bl\s',q[3]): bl[k]+=1
print('total',tot,'instr',len(L))
for k in sorted(b):
    if b[k]>tot*0.01: print('+%6x %5d %5.1f%%  sp %4.1f%%  calls %d'%(k*B,b[k],100*b[k]/tot,100*sp[k]/max(1,b[k]),bl[k]))

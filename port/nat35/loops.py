import re,sys
# gow2-nat35: backward branches of a dis.sh listing: loop ranges with instruction / sp-access counts. usage: loops.py <dis> [N]
L=open(sys.argv[1]).read().splitlines(); N=int(sys.argv[2]) if len(sys.argv)>2 else 12
ins=[(int(l.split(':')[0],16),l.split(':',1)[1].strip()) for l in L if ':' in l]
a0=ins[0][0]; out=[]
for a,t in ins:
    m=re.search(r'<F\+0x([0-9a-f]+)>',t)
    if m and re.match(r'(b|b\.\w+|cbz|cbnz|tbz|tbnz)\s',t):
        tgt=a0+int(m.group(1),16)
        if tgt<a:
            body=[x for x in ins if tgt<=x[0]<=a]
            out.append((tgt-a0,a-a0,len(body),sum(1 for x in body if '[sp' in x[1])))
out.sort(key=lambda x:x[2])
for o in out[:N]: print('loop +%x..+%x ins %d sp %d'%o)

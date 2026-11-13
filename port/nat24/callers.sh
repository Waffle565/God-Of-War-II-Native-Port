#!/bin/bash
# gow2-nat24: callers of a hot function (perf dwarf call graphs folded with nm). usage (WSL root): callers.sh <regex of callee> [bin] [rec] [N]
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'; B=/root/vu1h/${2:-pkbench_pkx24base}; f=${3:-vif_f1}
PKB_TYPED_ONLY=${TO:-1} $P record -q --call-graph dwarf,16384 -F 2000 -e cycles:u -o /root/vu1h/n24_cg.data $B "$R/$f.vifr" ${RUNS:-1500} ${REPS:-10} >/dev/null 2>&1
$P script -i /root/vu1h/n24_cg.data -F ip 2>/dev/null > /root/vu1h/n24_cg.txt
nm -C -n --defined-only $B | grep -iE ' [tw] ' > /root/vu1h/n24_nm.txt
python3 - /root/vu1h/n24_cg.txt /root/vu1h/n24_nm.txt "$1" ${4:-12} <<'PY'
import sys,bisect,collections,re
a=[];n=[]
for l in open(sys.argv[2]):
    p=l.rstrip('\n').split(' ',2)
    if len(p)==3: a.append(int(p[0],16)); n.append(p[2])
def nm(ip):
    i=bisect.bisect_right(a,ip)-1
    return n[i][:150] if i>=0 and ip-a[i]<0x100000 else '??'
rx=re.compile(sys.argv[3]); c=collections.Counter(); tot=0; stacks=open(sys.argv[1]).read().split('\n\n')
for s in stacks:
    ips=[int(x.strip(),16) for x in s.split('\n') if x.strip()]
    if not ips: continue
    tot+=1
    if rx.search(nm(ips[0])):
        names=[nm(x) for x in ips[1:4]]
        c[' <- '.join(names)]+=1
for k,v in c.most_common(int(sys.argv[4])): print("%5.1f%% %s"%(100*v/tot,k[:400]))
PY
rm -f /root/vu1h/n24_cg.data /root/vu1h/n24_cg.txt /root/vu1h/n24_nm.txt

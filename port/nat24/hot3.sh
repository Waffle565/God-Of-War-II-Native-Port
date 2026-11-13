#!/bin/bash
# gow2-nat24: perf profile of a pkbench build on one recording, samples folded into functions with nm (perf here has no symbol support).
# usage (WSL root): hot3.sh [bin] [recording] [N]
P=/usr/lib/linux-tools/6.18.54.1-microsoft-standard-WSL2/bin/perf
R='/mnt/c/Users/lovas/Claude/God Of War II/port/vu1rec'; B=/root/vu1h/${1:-pkbench_pkx24base}; f=${2:-vif_f1}
PKB_TYPED_ONLY=${TO:-1} $P record -q -e cycles:u -o /root/vu1h/n24_perf.data $B "$R/$f.vifr" 6000 ${REPS:-20} >/dev/null 2>&1
$P script -i /root/vu1h/n24_perf.data -F ip 2>/dev/null > /root/vu1h/n24_ips.txt
nm -C -n --defined-only $B | grep -iE ' [tw] ' > /root/vu1h/n24_nm.txt
python3 - /root/vu1h/n24_ips.txt /root/vu1h/n24_nm.txt ${3:-30} <<'PY'
import sys,bisect,collections
ips=[int(l.strip(),16) for l in open(sys.argv[1]) if l.strip()]
a=[];n=[]
for l in open(sys.argv[2]):
    p=l.rstrip('\n').split(' ',2)
    if len(p)<3: continue
    a.append(int(p[0],16)); n.append(p[2])
c=collections.Counter()
for ip in ips:
    i=bisect.bisect_right(a,ip)-1
    c[n[i][:140] if i>=0 and ip-a[i]<0x100000 else '??']+=1
t=len(ips)
for k,v in c.most_common(int(sys.argv[3])): print("%5.1f%% %s"%(100*v/t,k))
PY
rm -f /root/vu1h/n24_perf.data /root/vu1h/n24_ips.txt /root/vu1h/n24_nm.txt

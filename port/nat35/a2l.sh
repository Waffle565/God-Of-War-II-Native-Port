#!/bin/bash
# gow2-nat35: source lines of an annotated function's samples, summed per line (WSL). usage: a2l.sh <ann file> <elf> [N=40]
D="/mnt/c/Users/lovas/Claude/God Of War II/port/nat35"
awk '/^ *[0-9]+ +[0-9.]+ +[0-9a-f]+ /{ if ($1>0) print $3, $1}' "$D/$1" > /tmp/a2l_in.txt
cut -d' ' -f1 /tmp/a2l_in.txt | /opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line -e ${2:-/root/elf_update_nat34e.elf} -i -a | awk -v pat="${PAT:-pkt_part.inl}" '/^0x/{a=$1; first=1; next} first && index($0,pat){print a, $0; first=0}' > /tmp/a2l_out.txt
python3 - "$D/$1" ${3:-40} <<'PY'
import sys,collections
cnt={}
for l in open('/tmp/a2l_in.txt'):
    a,n=l.split(); cnt[int(a,16)]=int(n)
h=collections.Counter(); tot=sum(cnt.values())
for l in open('/tmp/a2l_out.txt'):
    a,src=l.split(' ',1); src=src.strip().split('/')[-1]; h[src]+=cnt.get(int(a,16),0)
for k,v in h.most_common(int(sys.argv[2])): print('%5d %5.1f%% %s'%(v,100*v/tot,k))
PY

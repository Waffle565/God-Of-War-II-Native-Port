#!/bin/bash
# gow2-nat35: like a2l.sh, but per address all inline frames in FILE (pkt_part.inl) joined, summed per chain. usage: a2l2.sh <ann> <elf> [N]
D="/mnt/c/Users/lovas/Claude/God Of War II/port/nat35"
awk '/^ *[0-9]+ +[0-9.]+ +[0-9a-f]+ /{ if ($1>0) print $3, $1}' "$D/$1" > /tmp/a2l_in.txt
cut -d' ' -f1 /tmp/a2l_in.txt | /opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line -e ${2:-/root/elf_update_nat34e.elf} -i -a > /tmp/a2l_raw.txt
python3 - ${3:-40} "${PAT:-pkt_part.inl}" "${LEV:-2}" <<'PY'
import sys,collections,re
N=int(sys.argv[1]); pat=sys.argv[2]; lev=int(sys.argv[3])
cnt={}
for l in open('/tmp/a2l_in.txt'):
    a,n=l.split(); cnt[int(a,16)]=int(n)
ch={}; cur=None
for l in open('/tmp/a2l_raw.txt'):
    l=l.strip()
    if l.startswith('0x'): cur=int(l,16); ch[cur]=[]; continue
    if pat in l: ch[cur].append(re.sub(r'.*/','',l).replace(pat+':','').split(' ')[0])
h=collections.Counter(); tot=sum(cnt.values())
for a,fr in ch.items():
    # outermost frames (the program body) first
    h['<'.join(fr[-lev:][::-1])]+=cnt.get(a,0)
for k,v in h.most_common(N): print('%5d %5.1f%% %s'%(v,100*v/tot,k))
PY

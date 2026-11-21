#!/bin/bash
# gow2-nat34: samples on acquire loads (ldar*: guarded statics / atomics) per function in a thread's fight samples. usage (WSL root): ldar.sh <run dir> <thread> [elf]
D="/mnt/c/Users/lovas/Claude/God Of War II/port/nat34"
E=${3:-/root/elf_update_iopn35b.elf}
B=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-
[ -f /root/dis_$(basename $E).txt ] || ${B}objdump -d --no-show-raw-insn $E | grep -E '^\s*[0-9a-f]+:\s+ldar|^[0-9a-f]+ <' > /root/dis_$(basename $E).txt
python3 - "$D/$1/pcs_$2.txt.gz" /root/dis_$(basename $E).txt <<'PY'
import sys,gzip,re,collections
h=collections.Counter();use=False;tot=0
for l in gzip.open(sys.argv[1],'rt'):
    p=l.split()
    if not p: continue
    if p[0]=='w': use=105000<=int(p[1])<=330000; continue
    if use and p[0]!='c': h[int(p[0],16)]+=int(p[1]); tot+=int(p[1])
fn=None;per=collections.Counter();n=0
for l in open(sys.argv[2]):
    m=re.match(r'([0-9a-f]+) <(.*)>:',l)
    if m: fn=m[2]; continue
    m=re.match(r'\s*([0-9a-f]+):',l)
    if m:
        c=h.get(int(m[1],16),0); per[fn]+=c; n+=c
print('total samples',tot,'on ldar',n,round(100*n/tot,2),'%')
for f,c in per.most_common(25): print(c, round(100*c/tot,2), f[:110])
PY

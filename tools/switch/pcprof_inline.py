#!/usr/bin/env python3
"""Share of a function's console PC samples per source line of the ps2_vu1_nat*.inl files, inline chains folded to the
first frame in such a file (switch_pcprof.py --lines stops at arm_neon.h / ps2_vu1_native.h). WSL, devkitA64 binutils.
usage: python3 pcprof_inline.py <pcs_<thread>.txt> <ps2EntryRunner.elf> <function name substring, e.g. 'vu1nat::runLit('>
Percentages are of all samples of the file (every window)."""
import sys,subprocess,collections,re
pcs,elf,fn=sys.argv[1],sys.argv[2],sys.argv[3]
nm='/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm'; a2l='/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line'
syms=[]
for l in subprocess.run([nm,'-C','-S','--defined-only','-n',elf],capture_output=True,text=True).stdout.splitlines():
    p=l.split(' ',3)
    if len(p)==4 and fn in p[3]: syms.append((int(p[0],16),int(p[1],16)))
h=collections.Counter(); tot=0
for l in open(pcs):
    p=l.split()
    if len(p)==2 and re.fullmatch(r'[0-9a-f]+',p[0]):
        o=int(p[0],16);c=int(p[1]); tot+=c
        if any(a<=o<a+s for a,s in syms): h[o]+=c
offs=list(h)
out=subprocess.run([a2l,'-i','-e',elf]+[hex(o) for o in offs],capture_output=True,text=True).stdout
# addr2line -i prints a variable number of lines per address; rerun per address in chunks is slow; use -a to delimit
out=subprocess.run([a2l,'-a','-i','-e',elf]+[hex(o) for o in offs],capture_output=True,text=True).stdout.splitlines()
res=collections.Counter(); cur=None; frames=[]
def flush():
    if cur is None: return
    pick=None
    for f in frames:
        b=f.rsplit('/',1)[-1].split(' ')[0]
        if 'nat' in b and 'native.h' not in b: pick=b; break
    res[pick or (frames[-1].rsplit('/',1)[-1] if frames else '?')]+=h[cur]
for l in out:
    if l.startswith('0x'):
        flush(); cur=int(l,16); frames=[]
    else: frames.append(l)
flush()
s=sum(h.values()); print('fn samples',s,'of',tot, f'{100*s/tot:.1f}%')
for k,v in res.most_common(40): print(f'{100*v/tot:5.2f}% {k}')

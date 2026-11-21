p='docs/iop-native.md'
L=open(p,encoding='utf-8',newline='').read().split('\n')
R=[l.rstrip('\r') for l in L]
assert R[19].startswith('| EE timers / IPU')
L[19]='| EE timers / IPU / DMA / GS privileged | native register services | unchanged, except (gow2-hw1) the movie DMA / display layer, the scratchpad copy and the GS FINISH handler: direct native calls, see "Direct hardware calls" below |'
i=R.index('4. The movie display / DMA layer, the scratchpad DMA polling and the FINISH CSR store (inventory above) as direct')
L[i:i+2]=['4. ~~The movie display / DMA layer, the scratchpad DMA polling and the FINISH CSR store~~ **done (gow2-hw1)**:','   "Direct hardware calls" below.']
j=[k for k,l in enumerate(R) if l.startswith('  (`[other]` R128 reads')][0]
L.insert(j+1,open('port/hw/doc_direct.md',encoding='utf-8').read().rstrip('\n'))
open(p,'w',encoding='utf-8',newline='').write('\n'.join(L))
print('ok')

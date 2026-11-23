"""Align the PCSX2 GS dump draw list (gsdump.py --merge output) with one frame of the port's [gs-hw-dump] lines and
print each matched pair: index, texture, verts, bbox, z range (PCSX2 | port).
usage: python -I seqcmp.py <draws.txt> <port run.log> [port frame index]"""
import re, sys, difflib
L = open(sys.argv[2], errors='replace').read().splitlines()
fi = int(sys.argv[3]) if len(sys.argv) > 3 else 0
idx = [i for i, l in enumerate(L) if '[gs-hw-dump]' in l]
starts = [k for k, i in enumerate(idx) if ' fbp=232 ' in L[i]]
sel = idx[starts[fi]:starts[fi + 1]]
f = lambda l: dict(re.findall(r'(\w+)=([-0-9a-fx.,]+)', l))
Q = []
for i in sel:
    d = f(L[i]); bb = L[i - 1]
    m = re.search(r'#\d+ (\S+) ', bb); d['bb'] = m.group(1) if m else '?'
    d['z'] = re.search(r'z=(\S+)', bb).group(1) if 'z=' in bb else '?'
    Q.append(d)
P = [f(l) for l in open(sys.argv[1]) if l.startswith('#') and 'verts' in l]
key = lambda d: (d['fbp'], d['tbp'] if d['tme'] == '1' else '-')
sm = difflib.SequenceMatcher(None, [key(d) for d in P], [key(d) for d in Q], autojunk=False)
for op, i1, i2, j1, j2 in sm.get_opcodes():
    for k in range(max(i2 - i1, j2 - j1)):
        p = P[i1 + k] if i1 + k < i2 else None
        q = Q[j1 + k] if j1 + k < j2 else None
        ps = f"P#{i1+k+1} {key(p)[1]} v={p['verts']} bb={p['bb']} z={p['z']}" if p else '-'
        qs = f"Q#{j1+k+1} {key(q)[1]} v={q['verts']} bb={q['bb']} z={q['z']}" if q else '-'
        print(('  ' if op == 'equal' else '! ') + ps.ljust(70) + ' | ' + qs)

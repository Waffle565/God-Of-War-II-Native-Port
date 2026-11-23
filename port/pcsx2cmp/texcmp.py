"""Texture use per frame, PCSX2 GS dump draw list (gsdump.py output) vs the port's [gs-hw-dump] lines (one frame).
usage: python -I texcmp.py <pcsx2 draws.txt> <port run.log> [frame index]"""
import re, collections, sys
L = [l for l in open(sys.argv[2], errors='replace') if '[gs-hw-dump]' in l]
frames = [[]]; last = 0
for l in L:
    fb = int(re.search(r' fb=(\d+)', l).group(1))
    if fb < last: frames.append([])
    last = fb; frames[-1].append(l)
f = frames[int(sys.argv[3]) if len(sys.argv) > 3 else 0]
def use(lines):
    n, v = collections.Counter(), collections.Counter()
    for l in lines:
        d = dict(re.findall(r'(\w+)=([0-9a-fx]+)', l))
        if 'verts' in d and d.get('tme') == '1' and d.get('fbp') == '8':
            k = (d['tbp'], d['tpsm']); n[k] += 1; v[k] += int(d['verts'])
    return n, v
pn, pv = use(f)
Pn, Pv = use(open(sys.argv[1]))
print('port frames', [len(x) for x in frames], 'port verts', sum(pv.values()), 'pcsx2 verts', sum(Pv.values()))
print('tbp tpsm | pcsx2 draws verts | port draws verts')
for k in sorted(set(Pn) | set(pn), key=lambda k: -max(Pv.get(k, 0), pv.get(k, 0))):
    a, b = Pv.get(k, 0), pv.get(k, 0)
    print(k, Pn.get(k, 0), a, '|', pn.get(k, 0), b, '' if (a > 0) == (b > 0) else ' <<<')

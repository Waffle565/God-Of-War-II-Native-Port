# gow2-partgpu: exact-string patcher keeping the file's line endings. usage: python rep.py <file> <spec.py>
# spec defines R = [(old, new), ...]; each old must occur exactly once
import sys
p = sys.argv[1]; s = open(p, newline='').read(); nl = '\r\n' if '\r\n' in s else '\n'
g = {}; exec(open(sys.argv[2]).read(), g)
for a, b in g['R']:
    a = a.replace('\r\n', '\n').replace('\n', nl); b = b.replace('\r\n', '\n').replace('\n', nl)
    c = s.count(a)
    if c != 1: print('NOMATCH', c, repr(a[:120])); sys.exit(1)
    s = s.replace(a, b)
open(p, 'w', newline='').write(s); print('OK', len(g['R']))

# gpu-wk: two linesamp reports side by side, one section (default: outer function), as % of the samples inside the exe
import re, sys
def load(p, sec):
    d, on, n = {}, False, 0
    for l in open(p, errors='replace'):
        if l.startswith('== '):
            on = l.strip()[3:].startswith(sec); continue
        if on:
            m = re.match(r'\s*[\d.]+%\s+(\d+)\s+(.*)', l)
            if m: d[m.group(2).strip()] = int(m.group(1))
    tot = sum(v for k, v in d.items() if k != '?')
    return d, tot
sec = sys.argv[3] if len(sys.argv) > 3 else 'outer'
a, ta = load(sys.argv[1], sec); b, tb = load(sys.argv[2], sec)
print('exe samples: %d vs %d' % (ta, tb))
keys = sorted(set(a) | set(b), key=lambda k: -(a.get(k, 0) / ta + b.get(k, 0) / tb))
for k in keys[:int(sys.argv[4]) if len(sys.argv) > 4 else 40]:
    if k == '?': continue
    print('%6d %6d  %s' % (a.get(k, 0), b.get(k, 0), k[:110]))

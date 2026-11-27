"""gpu-spr2: mean [gs-gl] category ms per 5 s window over the fight windows (busy_ms >= 1200) of console logs.
usage: python -I port/spr2/glcat.py <log.txt>..."""
import re, sys, collections
for p in sys.argv[1:]:
    s = collections.Counter(); n = 0
    for l in open(p, encoding='utf-8', errors='replace'):
        if not l.startswith('[gs-gl] window=') : continue
        b = float(re.search(r'busy_ms=([\d.]+)', l).group(1))
        if b < 1200: continue
        n += 1; s['busy'] += b
        for k, v, c in re.findall(r' ([a-z?]+)=([\d.]+)ms/(\d+)', l): s[k] += float(v); s[k + '#'] += int(c)
    print(p.split('port/')[-1], n, ' '.join(f'{k} {v / max(n, 1):.0f}' for k, v in s.items()))

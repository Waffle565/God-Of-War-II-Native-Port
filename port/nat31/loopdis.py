#!/usr/bin/env python3
"""gow2-nat31: the innermost loop (backward branch) around the first instruction matching a regex in /tmp/n27dis.txt:
its length and q-register stack accesses. usage: loopdis.py <regex> [dis file]"""
import re, sys
rx = re.compile(sys.argv[1]); f = sys.argv[2] if len(sys.argv) > 2 else '/tmp/n27dis.txt'
ins = []
for l in open(f):
    m = re.match(r'\s*([0-9a-f]+):\s*(.*)', l)
    if m: ins.append((int(m.group(1), 16), m.group(2)))
hit = next(a for a, t in ins if rx.search(t))
best = None
for a, t in ins:
    m = re.match(r'(b\.\w+|b|cbnz|cbz|tbnz|tbz)\s.*?([0-9a-f]{6,})\s*<', t)
    if m:
        tgt = int(m.group(2), 16)
        if tgt <= hit <= a and (best is None or a - tgt < best[1] - best[0]): best = (tgt, a)
lo, hi = best
body = [t for a, t in ins if lo <= a <= hi]
st = [t for t in body if re.search(r'(ldr|str|ldp|stp)\s+q\d+.*\[sp', t)]
print(f'loop {lo:x}..{hi:x}: {len(body)} insns, q-stack {len(st)}, fdiv {sum("fdiv" in t for t in body)}, loads {sum(t.startswith("ld") for t in body)}, stores {sum(t.startswith("st") for t in body)}')

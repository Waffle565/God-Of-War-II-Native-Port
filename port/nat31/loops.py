#!/usr/bin/env python3
"""gow2-nat31: every innermost loop (backward branch, >= MIN insns) of /tmp/n27dis.txt: size, q-stack accesses, fdiv. usage: loops.py [MIN=40]"""
import re, sys
mn = int(sys.argv[1]) if len(sys.argv) > 1 else 40
ins = []
for l in open('/tmp/n27dis.txt'):
    m = re.match(r'\s*([0-9a-f]+):\s*(.*)', l)
    if m: ins.append((int(m.group(1), 16), m.group(2)))
lo = []
for a, t in ins:
    m = re.match(r'(b\.\w+|b|cbnz|cbz|tbnz|tbz)\s.*?([0-9a-f]{6,})\s*<', t)
    if m and int(m.group(2), 16) < a: lo.append((int(m.group(2), 16), a))
for s, e in lo:
    if any(s <= s2 and e2 <= e and (s2, e2) != (s, e) for s2, e2 in lo): continue  # not innermost
    body = [t for a, t in ins if s <= a <= e]
    if len(body) < mn: continue
    print(f'{s:x}..{e:x} {len(body)} insns q-stack {sum(bool(re.search(r"(ldr|str|ldp|stp)\s+q\d+.*\[sp", t)) for t in body)} fdiv {sum("fdiv" in t for t in body)} fmul {sum(t.startswith("fmul") for t in body)}')

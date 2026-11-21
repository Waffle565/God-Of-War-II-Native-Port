#!/usr/bin/env python3
"""gow2-nat30: disassembly of one function annotated with PC-sample counts (WSL). usage: annot.py <pcs.gz> <elf> <lo_ms> <hi_ms> <symbol regex> [min_count=0] [out file]"""
import sys, gzip, subprocess, collections, re, bisect
pcs, elf, lo, hi, rx = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), re.compile(sys.argv[5])
B='/opt/devkitpro/devkitA64/bin/aarch64-none-elf-'
h = collections.Counter(); use = False
for l in gzip.open(pcs, 'rt'):
    p = l.split()
    if not p: continue
    if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
    if use and p[0] != 'c': h[int(p[0], 16)] += int(p[1])
syms = []
for l in subprocess.run([B+'nm', '-C', '--defined-only', '-n', elf], capture_output=True, text=True).stdout.splitlines():
    q = l.split(' ', 2)
    if len(q) == 3 and q[1] in 'tTwW': syms.append((int(q[0], 16), q[2]))
i = next(k for k, s in enumerate(syms) if rx.search(s[1]))
a0, a1 = syms[i][0], syms[i+1][0]
d = subprocess.run([B+'objdump', '-d', '--no-show-raw-insn', f'--start-address={a0}', f'--stop-address={a1}', elf], capture_output=True, text=True).stdout.splitlines()
tot = sum(n for a, n in h.items() if a0 <= a < a1)
out = open(sys.argv[7], 'w') if len(sys.argv) > 7 else sys.stdout
print(f'# {syms[i][1][:120]} {hex(a0)}..{hex(a1)} samples {tot}', file=out)
for l in d:
    m = re.match(r'\s*([0-9a-f]+):\s*(.*)', l)
    if not m: continue
    a = int(m.group(1), 16); n = h.get(a, 0)
    print(f'{n:6d} {100*n/max(1,tot):5.2f} {a:x} {m.group(2)[:90]}', file=out)

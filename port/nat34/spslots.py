#!/usr/bin/env python3
"""gow2-nat34: per stack slot, the stores / loads of one function (first match of a regex) in an ELF. usage (WSL): spslots.py <elf> @<regex file>"""
import re, subprocess, sys, collections
f = sys.argv[1]; rx = re.compile(open(sys.argv[2][1:]).read().strip())
B = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-'
for l in subprocess.run([B + 'nm', '-C', '-S', '--defined-only', f], capture_output=True, text=True).stdout.splitlines():
    q = l.split(' ', 3)
    if len(q) < 4 or q[2] not in 'tTwW' or not rx.search(q[3]): continue
    a, sz = int(q[0], 16), int(q[1], 16)
    d = subprocess.run([B + 'objdump', '-d', '--no-show-raw-insn', f'--start-address={a}', f'--stop-address={a + sz}', f], capture_output=True, text=True).stdout
    c = collections.Counter()
    for o, x in re.findall(r'^\s*[0-9a-f]+:\s+(\S+)\s*(.*)$', d, re.M):
        m = re.search(r'\[sp(?:, #(\d+))?\]', x)
        if m and (o.startswith('st') or o.startswith('ld')): c[(o[:2], int(m.group(1) or 0))] += 1
    print(q[3][:60]); print(' ', sorted(((k[1], k[0], v) for k, v in c.items() if v >= 3)))
    break

#!/usr/bin/env python3
"""gow2-nat34: frame size, instructions, static sp stores / loads of the functions matching a regex. usage (WSL): spst.py <obj|elf> <regex>"""
import re, subprocess, sys
f = sys.argv[1]; rx = re.compile(open(sys.argv[2][1:]).read().strip() if sys.argv[2].startswith("@") else sys.argv[2])
B = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-' if f.endswith('.elf') else 'aarch64-linux-gnu-'
mg = subprocess.run([B + 'nm', '-S', '--defined-only', f], capture_output=True, text=True).stdout.splitlines()
for i, l in enumerate(subprocess.run([B + 'nm', '-C', '-S', '--defined-only', f], capture_output=True, text=True).stdout.splitlines()):
    q = l.split(' ', 3)
    if len(q) < 4 or q[2] not in 'tTwW' or not rx.search(q[3]): continue
    a, sz = int(q[0], 16), int(q[1], 16)
    args = [f'--start-address={a}', f'--stop-address={a + sz}'] if f.endswith('.elf') else ['--disassemble=' + mg[i].split(' ', 3)[3]]
    d = subprocess.run([B + 'objdump', '-d', '--no-show-raw-insn'] + args + [f], capture_output=True, text=True).stdout
    ins = re.findall(r'^\s*[0-9a-f]+:\s+(\S+)\s*(.*)$', d, re.M)
    fr = next((x[1] for x in ins if x[0] == 'sub' and x[1].startswith('sp, sp')), '?')
    st = sum(1 for o, x in ins if o.startswith('st') and '[sp' in x); ld = sum(1 for o, x in ins if o.startswith('ld') and '[sp' in x)
    print(f'{q[3][:60]}: {sz} B, {len(ins)} instr, frame {fr}, sp stores {st}, sp loads {ld}')

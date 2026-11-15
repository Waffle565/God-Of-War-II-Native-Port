#!/usr/bin/env python3
"""gow2-ee1: classify GameThread PC samples inside the top N recompiled EE functions by host instruction kind.
WSL (devkitA64 objdump). usage: python3 insclass.py <pcs.txt.gz> <syms.txt.gz> <elf> <first_ms> <last_ms> [N=60]
Kinds: guest RAM access (register-offset addressing [xB, wI, uxtw|sxtw]), ctx/stack access (immediate offset),
range check (cmp against 0x1ffff..), branch, NEON (q/v regs), other ALU. Sample skid puts a stall on the next instruction."""
import gzip, sys, re, subprocess, collections
pcs, symf, elf, lo, hi = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
N = int(sys.argv[6]) if len(sys.argv) > 6 else 60
hist = collections.Counter(); use = False
for line in gzip.open(pcs, 'rt'):
    p = line.split()
    if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
    if use and len(p) == 2: hist[int(p[0], 16)] += int(p[1])
syms = []
for l in gzip.open(symf, 'rt'):
    q = l.rstrip('\n').split(' ', 2)
    if len(q) == 3 and q[1] in 'tTwW': syms.append((int(q[0], 16), q[2]))
syms.sort()
import bisect
addrs = [a for a, _ in syms]
fn = collections.Counter(); fnpcs = collections.defaultdict(collections.Counter)
for pc, n in hist.items():
    i = bisect.bisect_right(addrs, pc) - 1
    if i >= 0 and syms[i][1].startswith('sub_'):
        fn[i] += n; fnpcs[i][pc] += n
tot_ee = sum(fn.values())
kinds = collections.Counter(); covered = 0
for i, n in fn.most_common(N):
    a0, a1 = syms[i][0], syms[i + 1][0]
    out = subprocess.run(['/opt/devkitpro/devkitA64/bin/aarch64-none-elf-objdump', '-d', '--no-show-raw-insn',
                          f'--start-address={a0:#x}', f'--stop-address={a1:#x}', elf], capture_output=True, text=True).stdout
    ins = {}
    for l in out.splitlines():
        m = re.match(r'\s*([0-9a-f]+):\s+(\S+)\s*(.*)', l)
        if m: ins[int(m.group(1), 16)] = (m.group(2), m.group(3))
    for pc, c in fnpcs[i].items():
        op, args = ins.get(pc, ('?', ''))
        if re.search(r'\[x\d+, [wx]\d+, [us]xtw\]|\[x\d+, x\d+\]', args) and op.startswith(('ld', 'st')):
            k = 'guest RAM ' + ('load' if op.startswith('ld') else 'store')
        elif op.startswith(('ld', 'st')) and re.search(r'\[(sp|x29)', args): k = 'host stack'
        elif op.startswith(('ld', 'st')): k = 'ctx/struct ' + ('load' if op.startswith('ld') else 'store')
        elif op in ('cmp', 'cmn', 'tst') and '0x1ff' in args: k = 'range check'
        elif op.startswith(('b', 'cb', 'tb', 'ret')) and op not in ('bic', 'bfi', 'bfxil', 'bsl', 'bit', 'bif'): k = 'branch/call'
        elif re.search(r'\b[vq]\d+|\bs\d+\b|\bd\d+\b', args): k = 'NEON/FP'
        else: k = 'ALU/move'
        kinds[k] += c; covered += c
print(f'# EE code samples {tot_ee}, top {N} functions {covered} ({100*covered/max(tot_ee,1):.1f} %)')
for k, c in kinds.most_common():
    print(f'{100*c/covered:6.2f} %  {k}')

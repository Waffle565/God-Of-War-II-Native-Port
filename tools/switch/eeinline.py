#!/usr/bin/env python3
"""Where inside the hot recompiled EE functions the samples land (agent gow2-prof1, docs/profile.md): for the top N
sub_* functions of a GameThread PC-sample file, the innermost inline frame's source file of each sample
(addr2line -i: the generated function body vs inlined runtime helpers such as guest memory access, FPU / MMI macros).
WSL, devkitA64 binutils.  usage: python3 eeinline.py <pcs_GameThread.txt[.gz]> <elf> <first_ms> <last_ms> [N=30]"""
import sys, gzip, subprocess, collections, re, bisect
pcs, elf, lo, hi = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
N = int(sys.argv[5]) if len(sys.argv) > 5 else 30
nm = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm'; a2l = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line'
op = gzip.open(pcs, 'rt') if pcs.endswith('.gz') else open(pcs)
h = collections.Counter(); use = False
for l in op:
    p = l.split()
    if not p: continue
    if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
    if use and p[0] != 'c': h[int(p[0], 16)] += int(p[1])
syms = []
for l in subprocess.run([nm, '--defined-only', '-n', elf], capture_output=True, text=True).stdout.splitlines():
    q = l.split(' ', 2)
    if len(q) == 3 and q[1] in 'tTwW': syms.append((int(q[0], 16), q[2]))
addrs = [s[0] for s in syms]
fn = collections.Counter(); offs = collections.defaultdict(list)
for o, n in h.items():
    i = bisect.bisect_right(addrs, o) - 1
    s = syms[i][1] if i >= 0 else '?'
    if s.startswith('_Z') and 'sub_' in s[:20] or s.startswith('sub_'):
        fn[s] += n; offs[s].append(o)
tot = sum(h.values())
allcat = collections.Counter(); lines = collections.Counter()
for s, n in fn.most_common(N):
    os_ = offs[s]
    out = subprocess.run([a2l, '-a', '-i', '-e', elf] + [hex(o) for o in os_], capture_output=True, text=True).stdout.splitlines()
    cat = collections.Counter(); cur = None; first = None
    def flush():
        if cur is not None:
            f = (first or '?').rsplit('/', 1)[-1].split(':')[0]
            cat[f] += h[cur]
            if not f.startswith('sub_'): lines[(first or '?').rsplit('/', 1)[-1].split(' ')[0]] += h[cur]
    for line in out:
        if line.startswith('0x'):
            flush(); cur = int(line, 16); first = None
        elif first is None:
            first = line.strip()
    flush()
    allcat.update(cat)
    name = re.search(r'sub_[0-9A-Fa-f]{8}', s).group(0)
    print(f'{name} {100*n/tot:5.2f}%  ' + ', '.join(f'{k} {100*v/n:.0f}%' for k, v in cat.most_common(4)))
t = sum(allcat.values())
print('ALL top', N, ':', ', '.join(f'{k} {100*v/t:.1f}%' for k, v in allcat.most_common(12)))
print('helper lines (innermost inline frame outside the generated file), share of the top-N samples:')
for k, v in lines.most_common(25): print(f'  {100*v/t:5.2f}%  {k}')

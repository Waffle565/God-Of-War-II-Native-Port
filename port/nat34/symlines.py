#!/usr/bin/env python3
"""gow2-nat34: where inside one function the PC samples land (source lines, innermost inline frame + the frame in the
function's own file). WSL, devkitA64 binutils. usage: python3 symlines.py <pcs.txt.gz> <elf> <first_ms> <last_ms> <symbol regex> [N=30]"""
import sys, gzip, subprocess, collections, re, bisect
pcs, elf, lo, hi, rx = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), re.compile(sys.argv[5])
N = int(sys.argv[6]) if len(sys.argv) > 6 else 30
nm = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm'; a2l = '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line'
h = collections.Counter(); use = False
for l in (gzip.open(pcs, 'rt') if pcs.endswith('.gz') else open(pcs)):
    p = l.split()
    if not p: continue
    if p[0] == 'w': use = lo <= int(p[1]) <= hi; continue
    if use and p[0] != 'c': h[int(p[0], 16)] += int(p[1])
syms = []
for l in subprocess.run([nm, '-C', '--defined-only', '-n', elf], capture_output=True, text=True).stdout.splitlines():
    q = l.split(' ', 2)
    if len(q) == 3 and q[1] in 'tTwW': syms.append((int(q[0], 16), q[2]))
addrs = [s[0] for s in syms]
tot = sum(h.values()); mine = {}
for o, n in h.items():
    i = bisect.bisect_right(addrs, o) - 1
    if i >= 0 and rx.search(syms[i][1]): mine[o] = n
S = sum(mine.values())
print(f'# {S} of {tot} samples ({100*S/max(1,tot):.2f} %) in /{sys.argv[5]}/')
ad = sorted(mine)
out = subprocess.run([a2l, '-e', elf, '-i', '-C', '-f'] + [hex(a) for a in ad], capture_output=True, text=True).stdout.splitlines()
# addr2line -i prints (func, file:line) pairs per inline level; split per address by re-running per address is slow: use -a markers
out = subprocess.run([a2l, '-e', elf, '-i', '-C', '-f', '-a'] + [hex(a) for a in ad], capture_output=True, text=True).stdout.splitlines()
cur = None; frames = collections.defaultdict(list)
for l in out:
    if l.startswith('0x'): cur = int(l, 16); continue
    frames[cur].append(l)
inner = collections.Counter(); outer = collections.Counter(); addr = collections.Counter()
for a, n in mine.items():
    f = frames.get(a, [])
    lines = [f[i + 1].split(' (')[0].split('/')[-1] for i in range(0, len(f) - 1, 2)]
    fns = [f[i][:60] for i in range(0, len(f) - 1, 2)]
    import os
    if lines and os.environ.get('OUTER') and lines[-1] != os.environ['OUTER']: continue
    if lines:
        mf = os.environ.get('MIDFILE')
        if mf:
            mids = [x for x in lines if x.startswith(mf) and int(x.split(':')[1]) >= int(os.environ.get('MIDMIN', '0'))]
            if mids: lines = [mids[0]] + lines[1:]
        inner[f'{lines[0]}  [{fns[0]}]'] += n; outer[lines[-1]] += n
print('## innermost frame'); [print(f'{100*v/S:6.2f}%  {k}') for k, v in inner.most_common(N)]
print('## outermost (the function itself)'); [print(f'{100*v/S:6.2f}%  {k}') for k, v in outer.most_common(N)]

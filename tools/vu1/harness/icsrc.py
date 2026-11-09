"""icsrc.py <harness built with EXTRA=-g> <function name suffix> [top]: warm-pass instruction counts (icount.sh PCS=1
files) of one function summed per source line (addr2line -i: the inline chain folded to its innermost frame in a
ps2_vu1 source; DEPTH=k takes the k-th such frame, e.g. the caller of an inlined helper)."""
import collections, os, re, subprocess, sys
h, fn = sys.argv[1], sys.argv[2]
top = int(sys.argv[3]) if len(sys.argv) > 3 else 40
depth = int(os.environ.get('DEPTH', '1'))
D = '/root/vu1h'
def counts(r):
    return {int(a, 16): int(n) for a, n in (l.split() for l in open(f'{D}/pcs_{h}_{r}.txt'))}
c1, c3 = counts(1), counts(3)
re_f = re.compile(r'^([0-9a-f]+) <(.*)>:$')
re_i = re.compile(r'^\s+([0-9a-f]+):')
inside = False
addrs = []
for line in open(f'{D}/{h}.dis', errors='replace'):
    m = re_f.match(line)
    if m:
        inside = m.group(2).endswith(fn)
        continue
    if inside:
        m = re_i.match(line)
        if m:
            a = int(m.group(1), 16)
            n = (c3.get(a, 0) - c1.get(a, 0)) / 2
            if n > 0:
                addrs.append((a, n))
out = subprocess.run(['aarch64-linux-gnu-addr2line', '-i', '-a', '-e', f'{D}/{h}'] + [hex(a) for a, _ in addrs],
                     capture_output=True, text=True).stdout.split('\n')
chains, cur = {}, None
for line in out:
    if line.startswith('0x'):
        cur = int(line, 16)
        chains[cur] = []
    elif cur is not None and line:
        chains[cur].append(re.sub(r' \(discriminator \d+\)', '', line.split('/')[-1]))
by = collections.Counter()
for a, n in addrs:
    vu = [f for f in chains.get(a, []) if f.startswith('ps2_vu1')]
    by[vu[min(depth, len(vu)) - 1] if vu else (chains.get(a) or ['?'])[0]] += n
tot = sum(by.values())
print(f"total {tot:.0f}")
for k, v in by.most_common(top):
    print(f"{v:10.0f} {100 * v / tot:5.1f}%  {k}")

"""icrange.py <harness> <hex start> [min count]: as icann.py, for the function starting at an address (clones with
names that are prefixes of others); prints the hot instructions and the counts by source line groups."""
import collections, re, sys
h, start = sys.argv[1], int(sys.argv[2], 16)
lo = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
D = '/root/vu1h'
def counts(r):
    c = {}
    for line in open(f'{D}/pcs_{h}_{r}.txt'):
        a, n = line.split()
        c[int(a, 16)] = int(n)
    return c
c1, c3 = counts(1), counts(3)
re_f = re.compile(r'^([0-9a-f]+) <(.*)>:$')
re_i = re.compile(r'^\s+([0-9a-f]+):\s+[0-9a-f]{8}\s+(\S+)\s*(.*)$')
inside = False; tot = 0.0; ops = collections.Counter()
for line in open(f'{D}/{h}.dis', errors='replace'):
    m = re_f.match(line)
    if m:
        if inside:
            break
        inside = int(m.group(1), 16) == start
        continue
    if not inside:
        continue
    m = re_i.match(line)
    if not m:
        continue
    a = int(m.group(1), 16)
    n = (c3.get(a, 0) - c1.get(a, 0)) / 2
    tot += n; ops[m.group(2)] += n
    if n >= lo:
        print(f"{int(n):8d}  {m.group(1)}: {m.group(2)} {m.group(3)}")
print(f"total {int(tot)}")
print(' '.join(f"{k}={int(v)}" for k, v in ops.most_common(30)))

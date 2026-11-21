import sys, collections
# ann.py <cover> <module> <listing> <lo hex> <hi hex> [skip]: listing lines with coverage counts (17 windows), '-' = never
cov, mod, lst, lo, hi = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4],16), int(sys.argv[5],16)
skip = int(sys.argv[6]) if len(sys.argv) > 6 else 12
cnt = collections.Counter(); w = -1
for line in open(cov):
    if line.startswith('window'): w += 1; continue
    if w < skip: continue
    m, off, n = line.split()
    if m == mod: cnt[int(off,16)] += int(n)
for line in open(lst):
    try: a = int(line[:5],16)
    except ValueError: continue
    if lo <= a < hi:
        t = line[7:].rstrip()
        if t.strip() == 'nop': continue
        c = cnt.get(a, 0)
        print(f"{a:x} {c if c else '-':>5} {t[:60]}")

import sys, collections
# usage: cov.py <cover file> <module> [skipwindows]
path, mod = sys.argv[1], sys.argv[2]
skip = int(sys.argv[3]) if len(sys.argv) > 3 else 0
cnt = collections.Counter(); w = -1
for line in open(path):
    if line.startswith('window'):
        w += 1; continue
    if w < skip: continue
    m, off, n = line.split()
    if m == mod: cnt[int(off, 16)] += int(n)
offs = sorted(cnt)
# ranges of consecutive covered words
rng = []; 
for o in offs:
    if rng and o == rng[-1][1] + 4: rng[-1][1] = o; rng[-1][2] += cnt[o]
    else: rng.append([o, o, cnt[o]])
tot = sum(cnt.values())
print(f"{mod}: {len(offs)} pcs, {tot} instr, windows {w+1-skip}")
for a, b, n in rng:
    print(f"{a:x}-{b:x} {n}")

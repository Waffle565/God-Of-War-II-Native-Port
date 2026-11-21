#!/usr/bin/env python3
# gow2-iopn36: compare two IOP RAM dumps (PS2X_IOP_CMD0_DUMP / PS2X_IOP_CMD_DUMP, 2 MB each): differing byte ranges,
# optionally excluding ranges (hex lo-hi, e.g. 1fe000-1fff00 for callFunction's call stacks)
# usage: cmpram.py a.bin b.bin [lo-hi ...]
import sys

a = open(sys.argv[1], 'rb').read()
b = open(sys.argv[2], 'rb').read()
excl = [tuple(int(x, 16) for x in r.split('-')) for r in sys.argv[3:]]
n = min(len(a), len(b))
runs = []
i = 0
while i < n:
    if a[i] != b[i] and not any(lo <= i < hi for lo, hi in excl):
        j = i
        while j < n and a[j] != b[j]:
            j += 1
        runs.append((i, j))
        i = j
    else:
        i += 1
total = sum(j - i for i, j in runs)
print(f'sizes {len(a)} {len(b)}; differing bytes {total} in {len(runs)} ranges (excluded {len(excl)} ranges)')
for i, j in runs[:40]:
    print(f'  {i:06x}-{j:06x} ({j - i} bytes) a={a[i:min(j, i + 8)].hex()} b={b[i:min(j, i + 8)].hex()}')

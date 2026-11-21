#!/usr/bin/env python3
"""gow2-iopn28: compare two IOP RAM dumps (2 MB); print differing ranges (merged when < 16 bytes apart)."""
import sys
a = open(sys.argv[1], 'rb').read(); b = open(sys.argv[2], 'rb').read()
d = [i for i in range(min(len(a), len(b))) if a[i] != b[i]]
rs = []
for i in d:
    if rs and i - rs[-1][1] < 16: rs[-1][1] = i
    else: rs.append([i, i])
print(f"{len(d)} bytes differ in {len(rs)} ranges")
for s, e in rs[:40]: print(f"  {s:06x}-{e:06x} ({e - s + 1})")

#!/usr/bin/env python3
"""gow2-ram: EE RAM occupancy of port GOW_RAMDUMP dumps (gow_ram_<n>.bin, 32 MiB) in the ranges the runtime owns or used
to own. usage: ramuse.py <dump>... -> per range: 4 KB pages with any non-zero byte / total, and the non-zero spans."""
import sys
R = [('kernel 0x0-0x11d80', 0x0, 0x11d80), ('syscall mirror', 0x11d80, 0x12180), ('kernel 0x12180-0x14000', 0x12180, 0x14000),
     ('stacks B 0x14000-0x30000', 0x14000, 0x30000), ('pools 0x30000-0x61000', 0x30000, 0x61000),
     ('kernel 0x61000-0x62000', 0x61000, 0x62000), ('stacks A 0x62000-0x80000', 0x62000, 0x80000),
     ('user 0x80000-0xa0000', 0x80000, 0xa0000), ('private heap 0xa0000-0xff000', 0xa0000, 0xff000),
     ('0xff000-0x100000', 0xff000, 0x100000),
     ('old pools 0x1f00000-0x1f31000', 0x1f00000, 0x1f31000), ('old stacks 0x1f31000-0x1fe8000', 0x1f31000, 0x1fe8000),
     ('main stack 0x1fe8000-0x2000000', 0x1fe8000, 0x2000000)]
def spans(b, lo, hi, page=0x1000):
    out, cur = [], None
    for a in range(lo, hi, page):
        nz = any(b[a:a + page])
        if nz and cur is None: cur = a
        if not nz and cur is not None: out.append((cur, a)); cur = None
    if cur is not None: out.append((cur, hi))
    return out
for p in sys.argv[1:]:
    b = open(p, 'rb').read()
    print('==', p)
    for name, lo, hi in R:
        s = spans(b, lo, hi, 0x100 if hi - lo < 0x10000 else 0x1000)
        used = sum(e - a for a, e in s)
        print('  %-34s %6.1f%% nonzero  %s' % (name, 100.0 * used / (hi - lo), ' '.join('%x-%x' % x for x in s[:8]) + (' ..' if len(s) > 8 else '')))

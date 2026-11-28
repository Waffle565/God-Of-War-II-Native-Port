"""fullcheck: find code references (lui + addiu/ori/lw/sw... pairs) to EE addresses in SCUS_974.81 and the function
holding them (port/functions.csv). usage: elfref.py <hex addr | "string" | jal:<hex addr>> ...   (a quoted string is looked up first)"""
import bisect, csv, os, re, struct, sys
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..')
d = open(os.path.join(R, 'disc', 'SCUS_974.81'), 'rb').read()
phoff, = struct.unpack_from('<I', d, 0x1c); phn, = struct.unpack_from('<H', d, 0x2c)
segs = []
for i in range(phn):
    t, off, va, pa, fs, ms = struct.unpack_from('<6I', d, phoff + 32 * i)
    if t == 1: segs.append((va, off, fs))
def v2o(a):
    for va, off, fs in segs:
        if va <= a < va + fs: return off + a - va
def o2v(o):
    for va, off, fs in segs:
        if off <= o < off + fs: return va + o - off
fn = [(int(r['start'], 16), r['name']) for r in csv.DictReader(open(os.path.join(R, 'port', 'functions.csv')))]
fn.sort(); fs_ = [a for a, _ in fn]
def func(a):
    i = bisect.bisect_right(fs_, a) - 1
    return '%s' % (fn[i][1]) if i >= 0 else '?'
va, off, fs = segs[0]
words = struct.unpack_from('<%dI' % (fs // 4), d, off)
def refs(t):
    hi, lo = (t + 0x8000) >> 16, t & 0xffff
    out = []
    for i, w in enumerate(words):
        if w >> 26 == 0xf and (w & 0xffff) == hi:
            rt = (w >> 16) & 31
            for j in range(i + 1, min(i + 12, len(words))):
                x = words[j]; op = x >> 26
                if (x >> 21) & 31 == rt and (x & 0xffff) == lo and op in (9, 13, 0x23, 0x2b, 0x20, 0x24, 0x21, 0x25, 0x28, 0x29, 0x31, 0x39, 0x37, 0x3f, 0x1e, 0x1f):
                    out.append(va + 4 * j); break
    return out
for a in sys.argv[1:]:
    if a.startswith('jal:'):
        t = int(a[4:], 16); w = 0x0c000000 | (t >> 2)
        for i, x in enumerate(words):
            if x == w: print('  jal %x in %s' % (va + 4 * i, func(va + 4 * i)))
        continue
    if not re.fullmatch(r'(0x)?[0-9a-fA-F]+', a):
        o = d.find(a.encode() + b'\0'); t = o2v(o) if o >= 0 else None
        print('string', repr(a), 'at', hex(t) if t else None)
        if t is None: continue
    else:
        t = int(a, 16)
    for r in refs(t): print('  ref %x in %s' % (r, func(r)))

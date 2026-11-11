"""gow2-nat2: npart's code / ext / snippet hashes (ps2_vu1_nat_part.inl) of VU1 micro images. usage: parthash.py <bin>..."""
import sys
def fnv(b, h=1469598103934665603):
    for x in b: h = ((h ^ x) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return h
def rh(c, rr):
    h = 1469598103934665603
    for a, b in rr: h = fnv(c[a:b], h)
    return h
CODE = [(0, 0x770), (0xdb0, 0xe48), (0x10b8, 0x1ed0)]
EXT = [(0x7d8, 0x848), (0xf28, 0x10b8), (0x1ed0, 0x21c0)]
for p in sys.argv[1:]:
    c = open(p, 'rb').read()
    print(p[-30:], 'code %016x' % rh(c, CODE), 'ext %016x' % rh(c, EXT), ' '.join('%x-%x:%016x' % (a, b, fnv(c[a:b])) for a, b in EXT),
          'd10 %016x d88 %016x e40 %016x' % (fnv(c[0xd10:0xd88]), fnv(c[0xd88:0xdb0]), fnv(c[0xe48:0xf28])))

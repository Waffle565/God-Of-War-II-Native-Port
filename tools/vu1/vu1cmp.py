"""Compare captured GoW II VU1 micro-memories (GOW_VU1_CAPTURA) with GoW1's.

usage: python -I tools/vu1/vu1cmp.py <gow2 vu1_micro dir> <gow1 vu1_micro dir>
Reports: identical whole images, the fixed code 0x0000-0x2828 versions, module slots (0x350 bytes from 0x2828)
shared by content, and the share of GoW II's distinct instruction pairs (pc, words) that also occur in GoW1
(the vu1n blocks are keyed by pc + words, so that is what a GoW1 block set would cover)."""
import os, sys, glob, collections

def fnv(b, h=1469598103934665603):
    for x in b:
        h = ((h ^ x) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return h

def load(d):
    out = {}
    for p in glob.glob(os.path.join(d, 'vu1_*.bin')):
        out[os.path.basename(p)] = open(p, 'rb').read()
    return out

a, b = load(sys.argv[1]), load(sys.argv[2])
print('images: gow2 %d, gow1 %d, identical names %d' % (len(a), len(b), len(set(a) & set(b))))
fa = collections.Counter(fnv(v[:0x2828]) for v in a.values())
fb = collections.Counter(fnv(v[:0x2828]) for v in b.values())
print('fixed code versions gow2:', {('%016x' % k): n for k, n in fa.items()})
print('fixed code versions gow1:', {('%016x' % k): n for k, n in fb.items()})
print('fixed versions shared:', len(set(fa) & set(fb)))
def slots(imgs):
    s = set()
    for v in imgs.values():
        for o in range(0x2828, 0x4000 - 0x350 + 1, 0x350):
            c = v[o:o + 0x350]
            if any(c):
                s.add(c)
    return s
sa, sb = slots(a), slots(b)
print('module slot contents: gow2 %d, gow1 %d, shared %d' % (len(sa), len(sb), len(sa & sb)))
def pairs(imgs):
    s = set()
    for v in imgs.values():
        for pc in range(0, 0x4000, 8):
            w = v[pc:pc + 8]
            if any(w):
                s.add((pc, w))
    return s
pa, pb = pairs(a), pairs(b)
print('distinct (pc, pair): gow2 %d, also in gow1 %d (%.1f %%)' % (len(pa), len(pa & pb), 100.0 * len(pa & pb) / max(1, len(pa))))

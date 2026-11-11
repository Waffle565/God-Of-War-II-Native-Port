"""gow2-nat: synthetic replay records for a module entry the recordings never reach (docs/vu1.md "Native VU1 (gow2-nat)").
Copies the records whose micro memory holds the entry with hash FROM_HASH (ENTRY bytes), with the ENTRY bytes DELTA
further on (the module's other variant, same input layout, relative branches) copied over it: every batch that ran the
first variant then runs the second. The exact engine of the replay harness is the oracle for these records (their
recorded result hash is not theirs any more).
usage: synth_entry.py <out.rec> <state bytes> <from entry hash hex, top 32 bits> <entry bytes of the target> <delta> <in.rec>..."""
import struct
import sys

out, S, want, elen, delta = sys.argv[1], int(sys.argv[2]), int(sys.argv[3], 16), int(sys.argv[4]), int(sys.argv[5], 0)
R = 16 + S + 32768
R += (-R) % 8
M = (1 << 64) - 1


def fnv(x):
    h = 1469598103934665603
    for c in x:
        h = ((h ^ c) * 1099511628211) & M
    return h


fo = open(out, 'wb')
n = changed = 0
for fn in sys.argv[6:]:
    b = open(fn, 'rb').read()
    for i in range(len(b) // R):
        r = bytearray(b[i * R:(i + 1) * R])
        code = r[16 + S:16 + S + 16384]
        ent = [o for o in range(0x2828, 0x4000 - elen, 8) if fnv(code[o:o + elen]) >> 32 == want]
        if not ent:
            continue
        o = 16 + S + ent[0]
        r[o:o + elen] = r[o + delta:o + delta + elen]
        changed += 1
        fo.write(r)
        n += 1
print('records', n, 'patched', changed)

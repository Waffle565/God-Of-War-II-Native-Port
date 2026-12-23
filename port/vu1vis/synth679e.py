"""gow2-vu1vis: synthetic replay records for entry 679e9ed6 (no recording reaches it: ATLAS235 on the console). Copies the
records whose program holds a donor entry with the same input layout (RGBA at b - 1, XYZ at b: fb1e98cc / 7137d413, prime
count 2 like 679e) with 679e's module (248 bytes from the entry: both passes, their exits, the b back; relative branches
only, taken from a console GOW_VU1PKT_DECLDUMP program) copied over the donor: every batch that ran the donor runs 679e.
The replay harness's family mode compares the family with the exact engine on these records.
With ANY=1: every record whose first batch (header at itop + 69) names a lit-family module (prologue iaddiu vi14, vi0, 28)
gets 679e over that module instead (more runs; the data layout then differs, which the exactness check does not need).
usage: [ANY=1] synth679e.py <out.rec> <679e program .bin> <entry hex> <in.rec>..."""
import mmap, os, struct, sys
M = (1 << 64) - 1
def fnv(x):
    h = 1469598103934665603
    for c in x:
        h = ((h ^ c) * 1099511628211) & M
    return h
out, prog, ent = sys.argv[1], open(sys.argv[2], 'rb').read(), int(sys.argv[3], 16)
mod = prog[ent:ent + 248]
assert fnv(mod[:216]) == 0x679e9ed60480b91d
donors = {0xfb1e98cc46767e38: 112, 0x7137d4139625c88f: 144}
R = 16 + 664 + 32768
pro = bytes.fromhex('1c000e10ff020000')
fo = open(out, 'wb'); n = 0; cache = {}
for fn in sys.argv[4:]:
    with open(fn, 'rb') as f:
        m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        for i in range(len(m) // R):
            r = bytearray(m[i * R:(i + 1) * R])
            code = bytes(r[680:680 + 16384])
            if os.environ.get('ANY'):
                itop = struct.unpack_from('<I', r, 16 + 644)[0]
                e = (struct.unpack_from('<I', r, 680 + 16384 + ((itop + 69) & 0x3FF) * 16 + 4)[0] & 0x7FF) * 8
                if code[e:e + 8] == pro and e + 248 <= 16384:
                    r[680 + e:680 + e + 248] = mod
                    fo.write(r); n += 1
                continue
            k = hash(code)
            if k not in cache:
                offs = []
                for o in range(0x2800, 0x4000 - 248, 8):
                    if code[o:o + 8] == pro and any(fnv(code[o:o + l]) == h for h, l in donors.items()):
                        offs.append(o)
                cache[k] = offs
            if not cache[k]:
                continue
            for o in cache[k]:
                r[680 + o:680 + o + 248] = mod
            fo.write(r); n += 1
print(n, 'records')

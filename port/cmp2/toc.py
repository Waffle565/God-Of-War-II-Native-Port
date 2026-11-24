"""gow2-cmp2: read one file of the GoW II disc via GODOFWAR.TOC (36-byte records name[24] size copies first;
table words = 2048-byte sectors over PART1.PAK + PART2.PAK? see docs/disc.md). usage: toc.py <name> [unit]"""
import struct, sys, os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'disc')
t = open(os.path.join(D, 'GODOFWAR.TOC'), 'rb').read()
n = struct.unpack_from('<I', t)[0]
recs = {}
for i in range(n):
    nm, size, copies, first = struct.unpack_from('<24sIII', t, 4 + 36 * i)
    recs[nm.split(b'\0')[0].decode()] = (size, copies, first)
tab = struct.unpack_from('<%dI' % ((len(t) - 4 - 36 * n) // 4), t, 4 + 36 * n)
def read(name, unit=2048):
    size, copies, first = recs[name]
    off = tab[first] * unit
    p1 = os.path.getsize(os.path.join(D, 'PART1.PAK'))
    f, o = ('PART1.PAK', off) if off < p1 else ('PART2.PAK', off - p1)
    with open(os.path.join(D, f), 'rb') as h:
        h.seek(o); return h.read(size)
if __name__ == '__main__':
    nm = sys.argv[1]; print(recs[nm], [tab[recs[nm][2] + k] for k in range(recs[nm][1])])
    b = read(nm, int(sys.argv[2]) if len(sys.argv) > 2 else 2048); print(b[:64])

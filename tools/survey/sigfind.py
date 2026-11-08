"""Find GoW1 USA functions in GoW II by masked byte signature (same masking as sigmatch.py).

usage: python -I tools/survey/sigfind.py <gow1 elf> <gow2 elf> <gow1 funcmap.csv> ADDR [ADDR ...]
Prints per GoW1 address: the GoW II candidates (exact = whole body matches, prefix = first 12 words only).
"""
import csv, struct, sys

B = 0xFF000
IMM = {0x0F, 0x09, 0x0D, 0x0C, 0x0B, 0x0A, 0x19, 0x23, 0x2B, 0x1E, 0x1F, 0x20, 0x24, 0x21, 0x25, 0x28, 0x29, 0x37, 0x3F,
       0x31, 0x39, 0x27}


def mask(w):
    op = w >> 26
    if op in (2, 3):
        return w & 0xFC000000
    if op in IMM:
        return w & 0xFFFF0000
    return w


def main():
    g1 = open(sys.argv[1], 'rb').read()
    g2 = open(sys.argv[2], 'rb').read()
    fm = {int(r['Start'], 16): int(r['End'], 16) for r in csv.DictReader(open(sys.argv[3]))}
    end2 = min(len(g2), 0x2D7724 - B)
    w2 = [mask(struct.unpack_from('<I', g2, o)[0]) for o in range(0x1000, end2, 4)]
    for arg in sys.argv[4:]:
        a = int(arg, 16)
        n = max(2, min((fm.get(a, a + 64) - a) // 4, 256))
        sig = [mask(struct.unpack_from('<I', g1, a - B + 4 * i)[0]) for i in range(n)]
        k = min(12, n)
        hits = [i for i in range(len(w2) - n) if w2[i:i + k] == sig[:k]]
        out = []
        for i in hits:
            kind = 'exact' if w2[i:i + n] == sig else 'prefix'
            out.append(f'0x{0x100000 + 4 * i:08X}:{kind}')
        print(f'0x{a:08X} ({n} words): ' + (' '.join(out) if out else 'missing'))


main()

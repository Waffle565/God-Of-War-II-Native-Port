"""Summarise an inventory run log (docs/iop-native.md): IOP native / interpreted instructions and the interpreted
code (PS2X_IOP_NATIVE_STATS=1), EE hardware accesses (GOW_IO_HIST: generic path by pc, native register services by
op) and IOP hardware accesses (GOW_IOP_IO_HIST), each with the run time of its first access.
usage: python -I tools/iop/invsum.py <log> [<log> ...]"""
import re
import sys
from collections import Counter, defaultdict

REG = [(0x10000000, 0x10002000, 'EE timers'), (0x10002000, 0x10003000, 'IPU regs'), (0x10003000, 0x10003800, 'GIF regs'),
       (0x10003800, 0x10004000, 'VIF regs'), (0x10004000, 0x10008000, 'VIF/IPU FIFOs'), (0x10008000, 0x1000e000, 'DMA channels'),
       (0x1000e000, 0x1000f000, 'DMAC'), (0x1000f000, 0x1000f100, 'INTC'), (0x1000f100, 0x1000f200, 'SIO'),
       (0x1000f200, 0x1000f300, 'SIF regs'), (0x1000f500, 0x1000f600, 'DMAC enable'), (0x12000000, 0x12002000, 'GS priv'),
       (0x1f801000, 0x1f802000, 'IOP hw'), (0x1f808000, 0x1f809000, 'SIO2'), (0x1f900000, 0x1f901000, 'SPU2')]


def area(a):
    p = a & 0x1fffffff if 0x80000000 <= a < 0xc0000000 else a
    for lo, hi, n in REG:
        if lo <= p < hi:
            return n
    return 'other'


def main(paths):
    for path in paths:
        nat = interp = 0
        pcs = Counter()
        first = {}
        counts = {}
        iop_first = {}
        iop_counts = {}
        for line in open(path, encoding='utf-8', errors='replace'):
            m = re.search(r'\[IOP:native\] instructions native=(\d+) interpreted=(\d+)', line)
            if m:
                nat += int(m.group(1)); interp += int(m.group(2))
                tail = line.split('interp_pcs=', 1)
                if len(tail) == 2:
                    for tok in tail[1].split()[1:]:
                        if '=' in tok:
                            k, v = tok.rsplit('=', 1)
                            if v.isdigit():
                                pcs[k] += int(v)
                continue
            m = re.match(r'\[io-first\] t=([\d.]+) (\S+) ([0-9a-f]{8}) pc=([0-9a-f]{8}) ra=([0-9a-f]{8})', line)
            if m:
                first.setdefault((m.group(2), m.group(3), m.group(4), m.group(5)), float(m.group(1)))
                continue
            m = re.match(r'\[io-hist\] (\S+) ([0-9a-f]{8}) pc=([0-9a-f]{8}) ra=([0-9a-f]{8}) n=(\d+)', line)
            if m:
                counts[m.groups()[:4]] = int(m.group(5))
                continue
            m = re.match(r'\[iop-io-first\] t=([\d.]+) (\S) ([0-9a-f]{8})', line)
            if m:
                iop_first.setdefault((m.group(2), m.group(3)), float(m.group(1)))
                continue
            m = re.match(r'\[iop-io-hist\] (\S) ([0-9a-f]{8}) n=(\d+)', line)
            if m:
                iop_counts[(m.group(1), m.group(2))] = int(m.group(3))
        print(f'== {path}')
        tot = nat + interp
        print(f'IOP instructions: native {nat}  interpreted {interp}  ({100.0 * interp / tot if tot else 0:.4f} % interpreted)')
        for k, v in pcs.most_common(30):
            print(f'  interp {k} = {v}')
        keys = set(first) | set(counts)
        by_area = defaultdict(list)
        for k in keys:
            by_area[area(int(k[1], 16))].append(k)
        print(f'EE hardware access sites: {len(keys)}')
        for a in sorted(by_area):
            ks = sorted(by_area[a], key=lambda k: (k[1], k[0], k[2]))
            n = sum(counts.get(k, 0) for k in ks)
            print(f'  [{a}] sites {len(ks)} accesses {n}')
            for k in ks:
                print(f'    {k[0]:7} {k[1]} pc={k[2]} ra={k[3]} n={counts.get(k, "?")} first t={first.get(k, "?")}')
        print(f'IOP hardware registers: {len(set(iop_first) | set(iop_counts))}')
        for k in sorted(set(iop_first) | set(iop_counts), key=lambda k: (k[1], k[0])):
            print(f'    {k[0]} {k[1]} [{area(int(k[1], 16))}] n={iop_counts.get(k, "?")} first t={iop_first.get(k, "?")}')


if __name__ == '__main__':
    main(sys.argv[1:])

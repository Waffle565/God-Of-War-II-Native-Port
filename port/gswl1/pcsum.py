"""perf-gswl1: memmove callers on the GS thread from a GOW_PC_SAMPLE_LR run (port/gswl1/<run>.pcs, the sampler's 5 s blocks:
"w <ms> <samples> <failed>", "<pc offset hex> <count>", "c 7f <lr> <ra> <count>" for samples inside the LR range).
Only the blocks from --from ms on (the replay; default 0 = all). Symbolises with the build's ELF (aarch64 addr2line in WSL).
usage: python -I port/gswl1/pcsum.py <run.pcs> <wsl elf path> [--from ms] [--to ms] [--lo hex --hi hex]"""
import collections
import subprocess
import sys


def blocks(path, t_from, t_to=1 << 62):
    pcs, lrs, total = collections.Counter(), collections.Counter(), 0
    keep = False
    with open(path, encoding='ascii', errors='replace') as f:
        for ln in f:
            p = ln.split()
            if not p:
                continue
            if p[0] == 'w':
                keep = t_from <= int(p[1]) <= t_to
                if keep:
                    total += int(p[2])
            elif not keep:
                continue
            elif p[0] == 'c':
                if p[1] == '7f':
                    lrs[(int(p[2], 16), int(p[3], 16))] += int(p[4])
            else:
                pcs[int(p[0], 16)] += int(p[1])
    return pcs, lrs, total


def symbolise(elf, addrs, back=4):
    if not addrs:
        return {}
    args = ['wsl.exe', '-u', 'root', '--', '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line', '-f', '-C', '-e', elf]
    args += ["%x" % max(a - back, 0) for a in addrs]
    out = subprocess.run(args, capture_output=True, text=True, errors='replace').stdout.splitlines()
    res = {}
    for i, a in enumerate(addrs):
        fn = out[2 * i] if 2 * i < len(out) else '?'
        loc = out[2 * i + 1] if 2 * i + 1 < len(out) else '?'
        res[a] = (fn[:90], loc.rsplit('/', 1)[-1])
    return res


def main():
    a = sys.argv[1:]
    path, elf = a[0], a[1]
    opt = dict(zip(a[2::2], a[3::2]))
    lo, hi = int(opt.get('--lo', '3ccea40'), 16), int(opt.get('--hi', '3ccec80'), 16)
    pcs, lrs, total = blocks(path, int(opt.get("--from", "0")), int(opt.get("--to", str(1 << 62))))
    inr = sum(c for pc, c in pcs.items() if lo <= pc < hi)
    allpc = sum(pcs.values())
    print('samples %d (pc lines %d), memmove range %d = %.1f %%' % (total, allpc, inr, 100.0 * inr / max(allpc, 1)))
    by_lr = collections.Counter()
    for (lr, _ra), c in lrs.items():
        by_lr[lr] += c
    names = symbolise(elf, [x for x, _ in by_lr.most_common(25)])
    lr_total = sum(by_lr.values())
    for lr, c in by_lr.most_common(25):
        fn, loc = names.get(lr, ('?', '?'))
        print('%6d %5.1f %%  lr %07x  %s  %s' % (c, 100.0 * c / max(lr_total, 1), lr, loc, fn))
    top = collections.Counter({pc: c for pc, c in pcs.items()})
    names = symbolise(elf, [x for x, _ in top.most_common(15)], 0)
    print('top PCs:')
    for pc, c in top.most_common(15):
        fn, loc = names.get(pc, ('?', '?'))
        print('%6d %5.1f %%  pc %07x  %s  %s' % (c, 100.0 * c / max(allpc, 1), pc, loc, fn))


if __name__ == '__main__':
    main()

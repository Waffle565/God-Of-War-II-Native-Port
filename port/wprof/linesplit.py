#!/usr/bin/env python3
"""gow2-wprof: split the console sampler's samples (GOW_PC_SAMPLE pcs_<thread>.txt.gz) of the symbols matching a regex
by source line, with the inlined call chain (addr2line -i on the build's ELF in WSL; the Switch ELFs have full DWARF).
usage: linesplit.py <pcs.gz> <syms.gz> <wsl elf path> <lo_ms> <hi_ms> <frames> <symbol regex> [--top N] [--depth D]
Prints per matching symbol: ms/f, then the samples grouped (a) by the line of the symbol's own body where the inlined
chain starts (outermost frame = the symbol's source line: "which statement of tag()"), (b) by the innermost frame
(function + file:line). frames = frames in the window (fps * seconds), as port/opt/stages2.py."""
import sys, gzip, bisect, collections, re, subprocess, os


def load_syms(sp):
    s = []
    for l in gzip.open(sp, 'rt', errors='replace'):
        q = l.rstrip('\n').split(' ', 2)
        if len(q) == 3 and q[1] in 'tTwW':
            s.append((int(q[0], 16), q[2]))
    s.sort()
    return s


def main(a):
    pcs, sp, elf, lo, hi, fr, rx = a[1], a[2], a[3], int(a[4]), int(a[5]), float(a[6]), re.compile(a[7])
    top = int(a[a.index('--top') + 1]) if '--top' in a else 15
    s = load_syms(sp)
    ad = [x[0] for x in s]

    def sym(addr):
        i = bisect.bisect_right(ad, addr) - 1
        return s[i][1] if i >= 0 else '?'
    use = False; win = 0; tot = 0
    hits = collections.Counter()
    for l in gzip.open(pcs, 'rt'):
        p = l.split()
        if not p:
            continue
        if p[0] == 'w':
            use = lo <= int(p[1]) <= hi; win += use; continue
        if not use or p[0] == 'c':
            continue
        n = int(p[1]); tot += n
        pc = int(p[0], 16)
        if rx.search(sym(pc)):
            hits[pc] += n
    ms = win * 5000.0 / tot / fr
    pcl = sorted(hits)
    tmp = os.path.join(os.path.dirname(os.path.abspath(__file__)), '_addrs.txt')
    with open(tmp, 'w', newline='\n') as f:
        f.write(''.join('%x\n' % x for x in pcl))
    wtmp = subprocess.run(['wsl', '-u', 'root', '-e', 'wslpath', '-a', tmp.replace('\\', '/')], capture_output=True,
                          text=True).stdout.strip()
    out = subprocess.run(['wsl', '-u', 'root', '-e', 'sh', '-c', '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line '
                          '-a -i -f -C -e %s < "%s"' % (elf, wtmp)], capture_output=True, text=True).stdout.splitlines()
    os.remove(tmp)
    chains = {}; cur = None; fn = None
    for l in out:
        if l.startswith('0x'):
            cur = int(l, 16); chains[cur] = []; fn = None
        elif fn is None:
            fn = l
        else:
            loc = re.sub(r' \(discriminator \d+\)', '', l).split('/')[-1]
            chains[cur].append((re.sub(r'\(.*', '', fn)[-70:], loc)); fn = None
    bysym = collections.defaultdict(collections.Counter)
    for pc, n in hits.items():
        bysym[sym(pc)][pc] += n
    print('samples %d in %d windows, frames %.0f: %.4f ms per sample-per-frame' % (tot, win, fr, ms))
    for sname, c in sorted(bysym.items(), key=lambda kv: -sum(kv[1].values())):
        t = sum(c.values())
        print('\n### %.3f ms/f  %s' % (t * ms, sname[:150]))
        outer = collections.Counter(); inner = collections.Counter()
        for pc, n in c.items():
            ch = chains.get(pc) or [('?', '?')]
            o = ch[-1]
            nxt = ch[-2][0] if len(ch) > 1 else '(own code)'
            outer['%s -> %s' % (o[1], nxt)] += n
            inner['%s @ %s' % (ch[0][0], ch[0][1])] += n
        print('  (a) by statement of the symbol (outermost line -> first inlined callee):')
        for k, v in outer.most_common(top):
            print('    %6.3f ms/f %5.1f%%  %s' % (v * ms, 100.0 * v / t, k))
        print('  (b) by innermost frame:')
        for k, v in inner.most_common(top):
            print('    %6.3f ms/f %5.1f%%  %s' % (v * ms, 100.0 * v / t, k))


if __name__ == '__main__':
    main(sys.argv)

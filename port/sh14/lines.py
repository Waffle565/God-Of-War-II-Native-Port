#!/usr/bin/env python3
"""gpu-sh14: console sampler PCs (GOW_PC_SAMPLE pcs_<thread>.txt.gz) -> line level profile via addr2line -i.
usage: lines.py <pcs.gz> <elf in WSL> <lo_ms> <hi_ms> <frames> <out prefix> [top=80]
Writes <out>_func.txt (outer function), <out>_inl.txt (innermost inline function), <out>_line.txt (innermost file:line),
<out>_outline.txt (outer function + innermost line), all as ms/f (1 sample = 1 ms at GOW_PC_SAMPLE=1000)."""
import sys, gzip, collections, subprocess, os

def main(a):
    pcs, elf, lo, hi, fr, out = a[1], a[2], int(a[3]), int(a[4]), float(a[5]), a[6]
    top = int(a[7]) if len(a) > 7 else 80
    h = collections.Counter(); use = False; per = 1.0
    for l in gzip.open(pcs, 'rt'):
        p = l.split()
        if not p:
            continue
        if p[0] == 'w':
            use = lo <= int(p[1]) <= hi; continue
        if not use or p[0] == 'c':
            continue
        h[int(p[0], 16)] += int(p[1])
    addrs = sorted(h)
    tmp = out + '_addrs.txt'
    with open(tmp, 'w') as f:
        f.write('\n'.join('%x' % x for x in addrs) + '\n')
    wtmp = subprocess.check_output(['wsl', '-e', 'wslpath', '-a', os.path.abspath(tmp)]).decode().strip()
    res = subprocess.check_output(['wsl', '-e', 'bash', '-c',
        '/opt/devkitpro/devkitA64/bin/aarch64-none-elf-addr2line -a -f -i -C -e %s < "%s"' % (elf, wtmp)]).decode(errors='replace')
    # parse: 0x.. then pairs (func, file:line) innermost first
    frames = {}; cur = None
    lines = res.split('\n'); i = 0
    while i < len(lines):
        l = lines[i]
        if l.startswith('0x'):
            cur = int(l, 16); frames[cur] = []; i += 1; continue
        if cur is not None and i + 1 < len(lines):
            fl = lines[i + 1]
            fl = fl.split(' (discriminator')[0]
            fl = fl.replace('/root/', '').split('ps2xRuntime/')[-1]
            frames[cur].append((l[:140], fl)); i += 2; continue
        i += 1
    tot = sum(h.values())
    agg = {k: collections.Counter() for k in ('func', 'inl', 'line', 'outline', 'pair')}
    for ad, n in h.items():
        fs = frames.get(ad) or [('?', '?')]
        agg['func'][fs[-1][0]] += n
        agg['inl'][fs[0][0]] += n
        own = next((f for f in fs if not f[1].startswith(('/opt', '/home')) and '_deps' not in f[1]), fs[0])
        agg['line'][own[1]] += n
        agg['outline'][fs[-1][0][:70] + ' @ ' + own[1]] += n
        agg['pair'][fs[0][1].split('/')[-1] + ' <- ' + own[1] + ' [' + fs[-1][0][:40] + ']'] += n
    for k, c in agg.items():
        with open('%s_%s.txt' % (out, k), 'w') as f:
            f.write('# %s samples %d frames %.0f ms/f total %.2f\n' % (pcs, tot, fr, tot / fr))
            for name, n in c.most_common(top if k != 'line' else top * 3):
                f.write('%6.3f %5.1f%%  %s\n' % (n / fr, 100.0 * n / tot, name))
    os.remove(tmp)

if __name__ == '__main__':
    main(sys.argv)

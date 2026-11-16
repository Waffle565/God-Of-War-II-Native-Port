#!/usr/bin/env python3
"""gow2-ee2: per-function sampler comparison of two builds (e.g. update_ee2a 1b runs against the default's Pb runs).
usage: python -I abcmp2.py <syms on> <syms off> on:<run dir>... off:<run dir>... [--top N]
Self ms per frame (eeprof.py, fight t 105-330 s) of every EE function and of the runtime groups, averaged per side.
ratio = on / off; 'rel' = ratio / the EE code's overall ratio (< 1: the function gained more than the average)."""
import csv, os, re, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
tools = os.path.join(here, '..', '..', 'tools', 'switch')
son, soff = sys.argv[1], sys.argv[2]
top = 40
runs = {'on': [], 'off': []}
args = sys.argv[3:]
if '--top' in args:
    i = args.index('--top'); top = int(args[i + 1]); del args[i:i + 2]
for a in args:
    k, d = a.split(':', 1); runs[k].append(d)
def frame_ms(d):
    out = subprocess.run([sys.executable, '-I', os.path.join(tools, 'profsum.py'), os.path.join(d, 'log.txt')], capture_output=True, text=True).stdout
    return float(re.search(r'## fight.*frame ([0-9.]+) ms', out).group(1))
def prof(d, syms):
    fr = 225000.0 / frame_ms(d)
    c = os.path.join(d, 'ee_all.csv')
    out = subprocess.run([sys.executable, '-I', os.path.join(tools, 'eeprof.py'), os.path.join(d, 'pcs_GameThread.txt.gz'), syms, '105000', '330000',
                          '--frames', str(int(fr)), '--top', '3000', '--csv', c], capture_output=True, text=True).stdout
    groups = {}
    for l in out.split('## groups')[1].split('##')[0].splitlines():
        m = re.match(r'\s*[0-9.]+%\s+([0-9.]+) ms/f\s+(.*)', l)
        if m: groups[m.group(2).strip()] = float(m.group(1))
    fns = {r['function']: float(r['ms_per_frame']) for r in csv.DictReader(open(c))}
    return groups, fns
agg = {}
for k, syms in (('on', son), ('off', soff)):
    g, f = {}, {}
    for d in runs[k]:
        gg, ff = prof(d, syms)
        for x, v in gg.items(): g[x] = g.get(x, 0.0) + v / len(runs[k])
        for x, v in ff.items(): f[x] = f.get(x, 0.0) + v / len(runs[k])
    agg[k] = (g, f)
(gon, fon), (goff, foff) = agg['on'], agg['off']
print('groups ms/f (on / off):')
for x in sorted(set(gon) | set(goff), key=lambda x: -goff.get(x, 0)):
    print(f'  {x:40s} {gon.get(x, 0):6.2f} {goff.get(x, 0):6.2f}')
ee = gon.get('ee recompiled code', 0) / max(goff.get('ee recompiled code', 1e-9), 1e-9)
print(f'EE code ratio {ee:.3f}')
for x in sorted(foff, key=lambda x: -foff[x])[:top]:
    a, b = fon.get(x, 0.0), foff[x]
    r = a / b if b else float('nan')
    print(f'{x:28s} on {a:.4f} off {b:.4f}  ratio {r:.3f}  rel {r / ee:.3f}{"  LOSES" if r > 1.0 else ""}')

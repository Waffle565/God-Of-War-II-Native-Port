#!/usr/bin/env python3
"""gow2-ee2: per-function sampler A/B of the register-locals functions (update_ee1b, GOW_EE_XF on / off).
usage: python -I abcmp.py <xf list file> <syms> on:<run dir>... off:<run dir>...
Each run dir has pcs_GameThread.txt.gz and log.txt (console_hw.sh phase 1b / 1x with GOW_PC_SAMPLE). Per run: eeprof.py
(fight t 105-330 s) self ms per frame of every EE function; the control is the EE code outside the xf set (unchanged
code), so each xf function is compared as a share of the control (content differences between runs cancel).
Prints per xf function: ms/f on / off, share ratio on/off (< 1 = the register locals win)."""
import csv, os, re, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
tools = os.path.join(here, '..', '..', 'tools', 'switch')
xf = {l.strip() for l in open(sys.argv[1]) if l.strip()}
syms = sys.argv[2]
runs = {'on': [], 'off': []}
for a in sys.argv[3:]:
    k, d = a.split(':', 1); runs[k].append(d)
def frame_ms(d):
    out = subprocess.run([sys.executable, '-I', os.path.join(tools, 'profsum.py'), os.path.join(d, 'log.txt')], capture_output=True, text=True).stdout
    m = re.search(r'## fight.*frame ([0-9.]+) ms', out)
    return float(m.group(1))
def prof(d):
    fr = 225000.0 / frame_ms(d)
    c = os.path.join(d, 'ee_all.csv')
    subprocess.run([sys.executable, '-I', os.path.join(tools, 'eeprof.py'), os.path.join(d, 'pcs_GameThread.txt.gz'), syms, '105000', '330000',
                    '--frames', str(int(fr)), '--top', '3000', '--csv', c], capture_output=True, text=True)
    return {r['function']: float(r['ms_per_frame']) for r in csv.DictReader(open(c))}
agg = {}
for k in runs:
    tot = {}; ctl = 0.0
    for d in runs[k]:
        p = prof(d)
        ctl += sum(v for f, v in p.items() if f not in xf)
        for f, v in p.items(): tot[f] = tot.get(f, 0.0) + v
    n = len(runs[k])
    agg[k] = ({f: v / n for f, v in tot.items()}, ctl / n)
on, ctl_on = agg['on']; off, ctl_off = agg['off']
print(f'control (EE code outside the set) ms/f: on {ctl_on:.3f} off {ctl_off:.3f}')
print(f'set total ms/f: on {sum(on.get(f, 0) for f in xf):.3f} off {sum(off.get(f, 0) for f in xf):.3f}')
rows = []
for f in xf:
    a, b = on.get(f, 0.0), off.get(f, 0.0)
    r = (a / ctl_on) / (b / ctl_off) if b > 0 else float('nan')
    rows.append((b, f, a, r))
for b, f, a, r in sorted(rows, reverse=True):
    print(f'{f:28s} on {a:.4f} off {b:.4f} ms/f  share ratio {r:.3f}{"  LOSES" if r > 1.0 else ""}')

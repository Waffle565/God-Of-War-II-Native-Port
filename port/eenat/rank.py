#!/usr/bin/env python3
"""eenat-L00 (2026-12-24): the ranking and lot scripts of docs/ee-native-plan.md s. 1-3 and 7 (gow2-inv's were scratch).
usage: python -I port/eenat/rank.py [--samples <pcs_GameThread.txt.gz>] [--syms <syms_update_comb3.txt.gz>] [--no-prof]
Writes (port/eenat/rank/, git-ignored except rank.csv):
  ee_fight.csv / ee_pre.csv   tools/switch/eeprof.py on the console samples: F = t 105-330 s (--frames 10058), P = 0-105 s
  rank.csv                    every generated function: entry, lot, tag (F / P / S / native), F ms/f, P samples, guest
                              instructions, VU0 / FPU / MMI ops, direct / indirect call sites, resume PCs, direct callers
and lots.csv (next to this script) from the plan's per-lot function lists (s. 3), then checks: no function in two
lots, no native function in a lot, every lot function generated; prints the lot sums (fns, F ms/f, guest instr) and
the cumulative shares of s. 2. Tail lots: the plan's address ranges (s. 3 table T01-T12).
Native (excluded): bodies that are one ps2_stubs:: call (recomp.toml stubs), literal function-start addresses in
port/overrides/gow2_overrides.cpp replaceFunction calls, ps2_native_mc2 install addresses, port/ee1's applyEe1 (the
plan counts 124 incl. the overrides installed through address variables, which this literal scan does not see)."""
import argparse, collections, csv, gzip, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
ap = argparse.ArgumentParser()
ap.add_argument('--samples', default=os.path.join(ROOT, 'port', 'opt', 'p1', 'run1x', 'pcs_GameThread.txt.gz'))
ap.add_argument('--syms', default=r'D:\Claude Archive\GoW-Archive\gow2\port\mile\syms_update_comb3.txt.gz')
ap.add_argument('--gen', default=os.environ.get('EENAT_GEN', os.path.join(ROOT, 'port', 'output')))
ap.add_argument('--no-prof', action='store_true', help='reuse rank/ee_fight.csv / ee_pre.csv')
a = ap.parse_args()
OUT = os.path.join(HERE, 'rank'); os.makedirs(OUT, exist_ok=True)

# ---- F / P: eeprof.py on the console GameThread samples -------------------------------------------------------------
fcsv, pcsv = os.path.join(OUT, 'ee_fight.csv'), os.path.join(OUT, 'ee_pre.csv')
if not a.no_prof:
    ep = os.path.join(ROOT, 'tools', 'switch', 'eeprof.py')
    for lo, hi, extra, out in ((105000, 330000, ['--frames', '10058'], fcsv), (0, 104999, [], pcsv)):
        subprocess.run([sys.executable, '-I', ep, a.samples, a.syms, str(lo), str(hi), '--top', '100000', '--csv', out] + extra,
                       check=True, stdout=subprocess.DEVNULL)

def load_prof(p):
    d = {}
    if not os.path.exists(p): return d
    for r in csv.DictReader(open(p)):
        m = re.fullmatch(r'sub_([0-9A-F]{8})_0x[0-9a-f]+', r.get('function', ''))
        if m: d[int(m.group(1), 16)] = r
    return d
F, P = load_prof(fcsv), load_prof(pcsv)
def fms(r):
    for k in ('ms_per_frame', 'ms/f', 'msf', 'self_ms_f'):
        if k in r and r[k]: return float(r[k])
    return 0.0
def samples(r):
    for k in ('samples', 'self', 'n'):
        if k in r and r[k]: return int(float(r[k]))
    return 0

# ---- static columns of every generated function ---------------------------------------------------------------------
VU0 = re.compile(r'^\s*// 0x[0-9a-f]+: 0x[0-9a-f]+\s+(v\w+|lqc2|sqc2|qmfc2|qmtc2|cfc2|ctc2)\b', re.M)
FPU = re.compile(r'^\s*// 0x[0-9a-f]+: 0x[0-9a-f]+\s+(\w+\.s|lwc1|swc1|mfc1|mtc1|cfc1|ctc1)\b', re.M)
MMI = re.compile(r'^\s*// 0x[0-9a-f]+: 0x[0-9a-f]+\s+(p\w+|lq|sq|\w+1)\b', re.M)
INS = re.compile(r'^\s*// 0x[0-9a-f]+: 0x[0-9a-f]+\s+\w', re.M)
DCALL = re.compile(r'GuestBranchKind::DirectCall')
ICALL = re.compile(r'GuestBranchKind::IndirectCall')
TGT = re.compile(r'dispatchGuestBranch\(rdram, ctx, 0x([0-9A-F]+)u, 0x[0-9A-F]+u, 0x[0-9A-F]+u, PS2Runtime::GuestBranchKind::DirectCall')
stat, callers, fname = {}, collections.defaultdict(set), {}
for f in sorted(os.listdir(a.gen)):
    m = re.fullmatch(r'sub_([0-9A-F]{8})_0x[0-9a-f]+\.cpp', f)
    if not m: continue
    e = int(m.group(1), 16); fname[e] = f[:-4]
    t = open(os.path.join(a.gen, f), encoding='utf-8', errors='replace').read()
    head = t.split('ctx->pc = 0x%xu;' % e)[0]
    stub = bool(re.search(r'ps2_stubs::\w+\(rdram, ctx, runtime\);', t)) and len(INS.findall(t)) <= 1
    stat[e] = dict(instr=len(INS.findall(t)), vu0=len(VU0.findall(t)), fpu=len(FPU.findall(t)), mmi=len(MMI.findall(t)),
                   dcall=len(DCALL.findall(t)), icall=len(ICALL.findall(t)),
                   resumes=len(re.findall(r'case 0x[0-9a-f]+u: goto label_', head)), stub=stub)
    for x in TGT.findall(t): callers[int(x, 16)].add(e)

# ---- native functions -----------------------------------------------------------------------------------------------
native = {e for e, s in stat.items() if s['stub']}
ovr = open(os.path.join(ROOT, 'port', 'overrides', 'gow2_overrides.cpp'), encoding='utf-8', errors='replace').read()
native |= {int(x, 16) for x in re.findall(r'replaceFunction\(0x([0-9A-Fa-f]+)u', ovr) if int(x, 16) in stat}
native -= {0x126148, 0x14D000, 0x14E380}  # wrapped only with GOW_DL_DIAG (plan s. 1): guest code in the default
mc2 = os.path.join(ROOT, 'ext', 'PS2Recomp-comb10', 'ps2xRuntime', 'src', 'lib', 'Kernel', 'NativeMc2.cpp')
if os.path.exists(mc2):
    native |= {int(x, 16) for x in re.findall(r'0x(002B[0-9A-Fa-f]{4})u', open(mc2, errors='replace').read()) if int(x, 16) in stat}
native |= {0x27CB48, 0x27CC00, 0x18ADD0}

# ---- lots: the plan's lists (hot) and address ranges (tail) ---------------------------------------------------------
plan = open(os.path.join(ROOT, 'docs', 'ee-native-plan.md'), encoding='utf-8').read()
hot = collections.OrderedDict()
for m in re.finditer(r'^- \*\*(L\d\d)\*\* (.*)$', plan, re.M):
    for part in m.group(2).split('; '):
        x = re.match(r'`([0-9A-F]{6})` ([0-9.]+)', part.strip())
        if not x: continue
        e = int(x.group(1), 16)
        if e in hot: sys.exit(f'rank: 0x{e:06X} in two lots')
        if e in native: sys.exit(f'rank: 0x{e:06X} ({m.group(1)}) is native')
        if e not in stat: sys.exit(f'rank: 0x{e:06X} not generated')
        hot[e] = (m.group(1), x.group(2))  # ms/f as the plan writes it (lots.csv byte-identical)
tail = [(t, int(lo, 16), int(hi, 16)) for t, lo, hi in re.findall(r'^\| (T\d\d) \| 0x([0-9A-F]+)-0x([0-9A-F]+) \|', plan, re.M)]
def lot_of(e):
    if e in native: return '-'
    if e in hot: return hot[e][0]
    for t, lo, hi in tail:
        if lo <= e <= hi: return t
    return '?'

with open(os.path.join(HERE, 'lots.csv'), 'w', newline='\n') as f:
    f.write('lot,entry,f_ms,function\n')
    for e, (lot, ms) in hot.items(): f.write(f'{lot},0x{e:06X},{ms},{fname[e]}\n')
rows = []
for e in sorted(stat):
    s = stat[e]; fm = fms(F[e]) if e in F else 0.0; ps = samples(P[e]) if e in P else 0
    tag = 'native' if e in native else ('F' if e in F else ('P' if e in P else 'S'))
    rows.append([f'0x{e:06X}', lot_of(e), tag, f'{fm:.4f}', ps, s['instr'], s['vu0'], s['fpu'], s['mmi'], s['dcall'], s['icall'], s['resumes'], len(callers[e])])
with open(os.path.join(OUT, 'rank.csv'), 'w', newline='\n') as f:
    f.write('entry,lot,tag,f_ms,p_samples,instr,vu0,fpu,mmi,direct_calls,indirect_calls,resumes,direct_callers\n')
    for r in rows: f.write(','.join(str(x) for x in r) + '\n')

# ---- summary --------------------------------------------------------------------------------------------------------
print(f'generated {len(stat)}, native {len(native)} (literal scan; plan 124), left {len(stat) - len(native)}')
tot = sum(fms(r) for e, r in F.items() if e not in native)
fs = sorted((fms(r) for e, r in F.items() if e not in native), reverse=True)
if tot:
    cum = lambda n: 100.0 * sum(fs[:n]) / tot
    print(f'F: recompiled {tot:.2f} ms/f, {len(fs)} sampled; top 10 {cum(10):.1f} %, 40 {cum(40):.1f} %, 100 {cum(100):.1f} %, 200 {cum(200):.1f} %, 500 {cum(500):.1f} %')
by = collections.OrderedDict()
for e in sorted(stat):
    l = lot_of(e)
    if l in ('-', '?'): continue
    b = by.setdefault(l, [0, 0.0, 0]); b[0] += 1; b[1] += fms(F[e]) if e in F else 0.0; b[2] += stat[e]['instr']
for l in sorted(by): print(f'{l}: {by[l][0]} fns, F {by[l][1]:.3f} ms/f (plan list: {sum(float(ms) for _, (lt, ms) in hot.items() if lt == l):.3f}), {by[l][2]} instr')
unassigned = [e for e in stat if lot_of(e) == '?']
print(f'unassigned (outside every tail range, not hot, not native): {len(unassigned)}')

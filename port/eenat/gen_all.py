#!/usr/bin/env python3
"""eenat-L00 (2026-12-24): the lots' aggregator for a build (port/eenat/INTERFACE.md, docs/ee-native-plan.md L00 item 2).
usage: python -I gen_all.py <out dir> [--lots <dir>] [--gen <generated dir>] [--capture-all] [--only l01,l03]
  <out dir>     the build's runner folder (gets eenat_all.inc, eenat_<lot>.inc, eeplain_<function>.inc, eenat_dry.h,
                eenat_glue.h; earlier eenat_* / eeplain_* files there are removed first)
  --lots        lot files (default port/eenat/lots next to this script)
  --gen         plain generated code (default: EENAT_GEN or the main checkout's port/output)
  --capture-all every function of lots.csv gets its plain oracle + a capture wrapper (the C0 PC exe), not only the
                functions in the lots' tables
  --only        use only these lot files
  --capture-tail (eenat-CAP, implies --capture-all) also capture the tail lots' functions (rank/rank.csv lots T01-T12):
                their plain oracles go into own TUs eenat_tail_NN.cpp (--tail-per-tu functions each, own dry environment
                under a renamed ee1 namespace, unoptimized; the build must keep them out of the unity batches:
                port/eenat/pcbuild.sh with CAPTURE_TAIL=1); functions whose generated code the dry runtime cannot take
                (a direct sub_*() / ps2_syscalls:: call with the runtime, runtime->memory() / eeCycleLow) are left out
                and listed in <out dir>/eenat_tail_skipped.txt
Checks (stops with an error): a table function not owned by that lot in lots.csv, owned twice, missing in --gen, a
lot file without kDefaultOn / an EENAT_CODE section, a table entry without its nat_<ADDR> in the code."""
import argparse, csv, os, re, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ap = argparse.ArgumentParser()
ap.add_argument('out')
ap.add_argument('--lots', default=os.path.join(HERE, 'lots'))
ap.add_argument('--gen', default=os.environ.get('EENAT_GEN', os.path.join(HERE, '..', 'output')))
ap.add_argument('--capture-all', action='store_true')
ap.add_argument('--only', default='')
ap.add_argument('--capture-tail', action='store_true')
ap.add_argument('--tail-per-tu', type=int, default=100)
a = ap.parse_args()
if a.capture_tail: a.capture_all = True

def die(m):
    print('gen_all: ERROR ' + m); sys.exit(1)

owner, fname, order = {}, {}, []
for r in csv.DictReader(open(os.path.join(HERE, 'lots.csv'))):
    e = int(r['entry'], 16)
    if e in owner: die(f'0x{e:06X} twice in lots.csv')
    owner[e] = r['lot'].lower(); fname[e] = r['function']; order.append(e)

only = {x.strip().lower() for x in a.only.split(',') if x.strip()}
lots = []  # (lot, text, [entries])
if os.path.isdir(a.lots):
    for f in sorted(os.listdir(a.lots)):
        m = re.fullmatch(r'([lt]\d\d)\.inc', f)
        if not m or (only and m.group(1) not in only): continue
        lot = m.group(1); text = open(os.path.join(a.lots, f), encoding='utf-8').read()
        if 'EENAT_CODE' not in text or not re.search(r'\bkDefaultOn\b', text): die(f'{f}: needs an EENAT_CODE section with kDefaultOn')
        tab = text.split('EENAT_TABLE', 1)[1] if 'EENAT_TABLE' in text else ''
        ents = [int(x, 16) for x in re.findall(r'^\s*EENAT_FN\(\s*(?:0x)?([0-9A-Fa-f]{6})\s*\)', tab, re.M)]
        for e in ents:
            if owner.get(e) != lot: die(f'{f}: 0x{e:06X} is not {lot.upper()}\'s in lots.csv (owner {owner.get(e)})')
            if not re.search(rf'\bnat_{e:06X}\s*\(', text): die(f'{f}: EENAT_FN({e:06X}) without nat_{e:06X}')
        if len(set(ents)) != len(ents): die(f'{f}: a function twice in the table')
        lots.append((lot, text, ents))

# tail functions (eenat-CAP): rank.csv lots T01-T12, the generated file by address
tail = []  # (entry, function name)
tail_skipped = []
tail_owned = set()  # T-lot rows of lots.csv that the tail TUs capture (kept out of the main TU's plain oracles)
if a.capture_tail:
    byaddr = {}
    for f in os.listdir(a.gen):
        m = re.fullmatch(r'(\w+_0x([0-9a-f]+))\.cpp', f)
        if m: byaddr[int(m.group(2), 16)] = m.group(1)
    # runtime->memory().eeTimerLoad / eeTimerStore: the dry runtime has them (dry.h DryMem, eenat-L00b)
    bad = re.compile(r'\b[A-Za-z_][\w:]*\(rdram, ctx, runtime\)|runtime->memory\(\)\.(?!eeTimer)|runtime->eeCycleLow')
    nativeset = {e for _, _, ents in lots for e in ents}
    for r in csv.DictReader(open(os.path.join(HERE, 'rank', 'rank.csv'))):
        if not r['lot'].startswith('T'): continue
        e = int(r['entry'], 16)
        if e in owner:
            # a T lot's row merged into lots.csv: captured here (own TU) unless a lot table makes it a native, whose
            # plain oracle then sits in the main TU with its capture wrapper (eenat-L00b)
            if not owner[e].startswith('t'): die(f'tail 0x{e:06X} ({r["lot"]}) is also in lots.csv as {owner[e].upper()}\'s')
            if e in nativeset: continue
            tail_owned.add(e)
        fn = byaddr.get(e)
        if not fn: tail_skipped.append(f'{r["lot"]} 0x{e:06X} no generated file'); continue
        m = bad.search(open(os.path.join(a.gen, fn + '.cpp'), encoding='utf-8').read())
        if m: tail_skipped.append(f'{r["lot"]} 0x{e:06X} {fn}: {m.group(0)}'); continue
        tail.append((e, fn))

def resumes(fn):
    p = os.path.join(a.gen, fn + '.cpp')
    if not os.path.exists(p): die(f'{p} missing')
    t = open(p, encoding='utf-8').read()
    entry = int(fn.split('_0x')[1], 16)
    head = t.split('ctx->pc = 0x%xu;' % entry)[0]
    return t, [int(x, 16) for x in re.findall(r'case 0x([0-9a-f]+)u: goto label_', head)]

natives = [(lot, e) for lot, _, ents in lots for e in ents]
plainset = set(e for _, e in natives) | ((set(order) - tail_owned) if a.capture_all else set())
plain = [e for e in order if e in plainset]

os.makedirs(a.out, exist_ok=True)
for f in os.listdir(a.out):
    if f in ('eenat_dry.h', 'eenat_glue.h'): continue  # rewritten below only when changed
    if a.capture_tail and re.fullmatch(r'eenat_tail_\d\d\.cpp', f): continue  # rewritten below only when changed (mtime: no rebuild)
    if f.startswith('eenat_') or f.startswith('eeplain_'): os.remove(os.path.join(a.out, f))
for src, dst in (('dry.h', 'eenat_dry.h'), ('glue.h', 'eenat_glue.h')):  # kept when unchanged (mtime: the tail TUs include eenat_dry.h)
    s, d = os.path.join(HERE, src), os.path.join(a.out, dst)
    if not (os.path.exists(d) and open(s, 'rb').read() == open(d, 'rb').read()): shutil.copyfile(s, d)
res = {}; sites = {}
SITE = re.compile(r'dispatchGuestBranch\(rdram, ctx, [^,]+, 0x([0-9A-Fa-f]+)u, 0x([0-9A-Fa-f]+)u, PS2Runtime::GuestBranchKind::(\w+)')
for e in plain:
    t, res[e] = resumes(fname[e])
    # body-coverage points of the harness (eenat-L00b): every resume PC (checkpoint resumes + call fall-throughs, the
    # `case 0x...: goto label_` list) plus the source of every dispatch without a fall-through (IndirectJump / tail
    # jumps); the diagnostic return is not a point. The harness keys a reached call by its fall (else its source) and a
    # reached checkpoint by the resume pc it stored, so both name the same point.
    pts = set(res[e])
    for m in SITE.finditer(t):
        if m.group(3) == 'Return': continue
        fall = int(m.group(2), 16)
        pts.add(fall if fall else int(m.group(1), 16))
    sites[e] = sorted(pts)
    open(os.path.join(a.out, f'eeplain_{fname[e]}.inc'), 'w', encoding='utf-8', newline='\n').write(t)
# tail TUs: each its own dry environment (dry.h's statics) under the namespace eenatT<NN> (the token ee1 renamed)
ntail = (len(tail) + a.tail_per_tu - 1) // a.tail_per_tu if tail else 0
tailref = {}  # entry -> (tu, index)
DRYMAC = ['READ8(a) ee1::dryLoad<uint8_t>(rdram, (uint32_t)(a))', 'READ16(a) ee1::dryLoad<uint16_t>(rdram, (uint32_t)(a))',
          'READ32(a) ee1::dryLoad<uint32_t>(rdram, (uint32_t)(a))', 'READ64(a) ee1::dryLoad<uint64_t>(rdram, (uint32_t)(a))',
          'READ128(a) ee1::dryLoad<__m128i>(rdram, (uint32_t)(a) & ~0xFu)',
          'WRITE8(a, v) ee1::dryStore<uint8_t>((uint32_t)(a), (uint8_t)(v))', 'WRITE16(a, v) ee1::dryStore<uint16_t>((uint32_t)(a), (uint16_t)(v))',
          'WRITE32(a, v) ee1::dryStore<uint32_t>((uint32_t)(a), (uint32_t)(v))', 'WRITE64(a, v) ee1::dryStore<uint64_t>((uint32_t)(a), (uint64_t)(v))',
          'WRITE128(a, v) ee1::dryStore<__m128i>((uint32_t)(a) & ~0xFu, (v))'] + \
         [f'FAST_{op}{n}({"a" if op == "READ" else "a, v"}) {op}{n}({"a" if op == "READ" else "a, v"})' for op in ('READ', 'WRITE') for n in (8, 16, 32, 64, 128)]
for k in range(ntail):
    part = tail[k * a.tail_per_tu:(k + 1) * a.tail_per_tu]
    T = ['// generated by port/eenat/gen_all.py --capture-tail (do not edit): dry plain oracles of tail functions for the capture',
         '#include <stdexcept>', '#include <cstdio>', '#include <cstdlib>', '#include <cstring>', '#include <type_traits>',
         '#include "ps2_runtime_macros.h"', '#include "ps2_runtime.h"', '#include <ps2_recompiled_functions.h>',
         '#include <ps2_recompiled_stubs.h>', '#include "ps2_syscalls.h"', '#include "ps2_stubs.h"',
         '#pragma optimize("", off)', f'#define ee1 eenatT{k:02d}', '#include "eenat_dry.h"']
    T += [f'#undef {m.split("(")[0]}' for m in DRYMAC] + [f'#define {m}' for m in DRYMAC] + ['#define PS2Runtime ee1::DryRuntime']
    for i, (e, fn) in enumerate(part):
        tailref[e] = (k, i)
        T += [f'#define {fn} eenatTPlain_{e:06X}', f'#include "{fn}.cpp"', f'#undef {fn}']
    T += ['#undef PS2Runtime', 'static const ee1::DryFn kFns[] = {' + ', '.join(f'eenatTPlain_{e:06X}' for e, _ in part) + '};',
          'bool eenatLiveHwSrc(uint32_t addr, uint32_t &v);',
          f'bool eenatTailRun{k:02d}(int i, uint8_t *rdram, R5900Context *ctx, ee1::DryObserver obs, uint32_t *why)',
          '{',
          '    ee1::g_dryHwSrc = eenatLiveHwSrc; ee1::dryHwBegin();',
          '    ee1::g_dry = &ee1::g_dryB; ee1::g_dryB.reset(); ee1::g_dryObs = obs;',
          '    { ee1::DryRuntime dr; kFns[i](rdram, ctx, &dr); }',
          '    ee1::g_dryObs = nullptr; ee1::g_dry = nullptr;',
          '    why[0] = ee1::g_dryB.skipKind; why[1] = ee1::g_dryB.skipAddr;',
          '    return ee1::g_dryB.skip;',
          '}']
    tp, body = os.path.join(a.out, f'eenat_tail_{k:02d}.cpp'), '\n'.join(T) + '\n'
    if not os.path.exists(tp) or open(tp, encoding='utf-8', newline='').read() != body:
        open(tp, 'w', encoding='utf-8', newline='\n').write(body)
for f in os.listdir(a.out):
    m = re.fullmatch(r'eenat_tail_(\d\d)\.cpp', f)
    if m and int(m.group(1)) >= ntail: os.remove(os.path.join(a.out, f))
if a.capture_tail:
    open(os.path.join(a.out, 'eenat_tail_skipped.txt'), 'w', newline='\n').write('\n'.join(tail_skipped) + '\n')

for lot, text, _ in lots:
    open(os.path.join(a.out, f'eenat_{lot}.inc'), 'w', encoding='utf-8', newline='\n').write(text)

L = ['// generated by port/eenat/gen_all.py (do not edit): included by gow2_ee_native.cpp in its REAL / DRY / GLUE sections',
     f'// lots: {", ".join(l for l, _, _ in lots) or "none"}; natives {len(natives)}; plain oracles {len(plain)}'
     + (' (capture-all)' if a.capture_all else ''),
     '#if defined(EENAT_ALL_REAL)']
for lot, _, _ in lots:
    L += [f'namespace eenat {{ namespace {lot} {{', '#define EENAT_CODE', f'#include "eenat_{lot}.inc"', '#undef EENAT_CODE', '} }']
L.append('#elif defined(EENAT_ALL_DRY)')
for e in plain:
    fn = fname[e]
    L += [f'#define {fn} eenatPlain_{e:06X}', f'#include "eeplain_{fn}.inc"', f'#undef {fn}']
L += ['#elif defined(EENAT_ALL_GLUE)', '#include "eenat_glue.h"']
L += [f'bool eenatTailRun{k:02d}(int, uint8_t *, R5900Context *, ee1::DryObserver, uint32_t *);' for k in range(ntail)]
L += ['namespace eenat', '{']
L.append('static Lot g_lots[] = {' + ', '.join(f'{{"{lot.upper()}", {lot}::kDefaultOn, false, {len(ents)}}}' for lot, _, ents in lots) + ('' if lots else '{"none", false, false, 0}') + '};')
L.append(f'static constexpr int kLots = {len(lots)};')
for i, (lot, e) in enumerate(natives):
    pcs = ', '.join(f'0x{x:08X}u' for x in [e] + res[e])
    L += [f'static ee1::Stats g_st_{e:06X}{{"eenat {lot.upper()} 0x{e:06X}"}};',
          f'static const uint32_t g_pcs_{e:06X}[] = {{{pcs}}};',
          f'static const uint32_t g_sites_{e:06X}[] = {{{", ".join(f"0x{x:08X}u" for x in sites[e]) or "0u"}}};',
          f'static void natDry_{e:06X}(uint8_t *rdram, R5900Context *ctx) {{ ee1::DryEnv env{{rdram, ctx}}; {lot}::nat_{e:06X}(env, ctx); }}',
          f'static void real_{e:06X}(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)',
          '{',
          f'    if (PS2_UNLIKELY(ee1::mode() == 2)) checkNative(g_st_{e:06X}, 0x{e:08X}u, rdram, ctx, natDry_{e:06X}, eenatPlain_{e:06X});',
          '    ee1::RealEnv env{rdram, ctx, runtime};',
          f'    {lot}::nat_{e:06X}(env, ctx);',
          '}']
lotidx = {lot: i for i, (lot, _, _) in enumerate(lots)}
L.append('struct Nat { int lot; uint32_t entry; const uint32_t *pcs; int npcs; PS2Runtime::RecompiledFunction fn; };')
L.append('static const Nat g_nats[] = {' + ', '.join(f'{{{lotidx[lot]}, 0x{e:08X}u, g_pcs_{e:06X}, {1 + len(res[e])}, real_{e:06X}}}' for lot, e in natives) + ('' if natives else '{-1, 0u, nullptr, 0, nullptr}') + '};')
L.append(f'static constexpr int kNats = {len(natives)};')
caps = [f'{{0x{e:08X}u, eenatPlain_{e:06X}, nullptr, 0, 0, 1, 0, {{}}}}' for e in plain] + \
       [f'{{0x{e:08X}u, nullptr, nullptr, 0, 0, 1, 0, {{}}, eenatTailRun{tailref[e][0]:02d}, {tailref[e][1]}}}' for e, _ in tail]
L.append('static Cap g_caps[] = {' + ', '.join(caps) + ('' if caps else '{0u, nullptr, nullptr, 0, 0, 1, 0, {}}') + '};')
L.append(f'static constexpr int kCaps = {len(caps)};')
L.append('template <int I> static void capWrap(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime) { capture(g_caps[I], rdram, ctx); g_caps[I].prev(rdram, ctx, runtime); }')
L.append('static const PS2Runtime::RecompiledFunction g_capWraps[] = {' + ', '.join(f'capWrap<{i}>' for i in range(len(caps))) + ('' if caps else 'nullptr') + '};')
L += ['static void applyLots(PS2Runtime &runtime, int mode)',
      '{',
      '    resolveLots(g_lots, kLots);',
      '    hwInit(runtime); // dry runs read the EE timers through the live runtime (dry.h dryHwRead)',
      '    int on = 0, off = 0;',
      '    if (mode != 0)',
      '        for (int i = 0; i < kNats; ++i)',
      '        {',
      '            const Nat &n = g_nats[i];',
      '            if (!g_lots[n.lot].on || isOff(n.entry) || runtime.lookupFunction(n.entry) == nullptr) { ++off; continue; }',
      '            for (int k = 0; k < n.npcs; ++k) runtime.replaceFunction(n.pcs[k], n.fn);',
      '            ++on;',
      '        }',
      '    for (int i = 0; i < kLots; ++i) std::fprintf(stderr, "[eenat] lot %s %s (%d functions)\\n", g_lots[i].name, g_lots[i].on && mode != 0 ? "on" : "off", g_lots[i].fns);',
      '    std::fprintf(stderr, "[eenat] natives on %d, off %d, mode %d\\n", on, off, mode);',
      '    if (kCaps && captureOpen())',
      '    {',
      '        int n = 0;',
      '        for (int i = 0; i < kCaps; ++i)',
      '            if ((g_caps[i].prev = runtime.lookupFunction(g_caps[i].entry)) != nullptr) { runtime.replaceFunction(g_caps[i].entry, g_capWraps[i]); ++n; }',
      '        std::fprintf(stderr, "[eenat] capture wrappers %d of %d\\n", n, kCaps);',
      '    }',
      '}',
      '} // namespace eenat']
# the harness's table (tools/eenat/replay.cpp): no runtime, only the dry forms
L += ['#elif defined(EENAT_ALL_HARNESS)', 'namespace eenat', '{',
      'struct HFn { const char *lot; uint32_t entry; const uint32_t *pcs; int npcs; void (*nat)(uint8_t *, R5900Context *); ee1::DryFn plain; const uint32_t *sites; int nsites; };']
for lot, e in natives:
    pcs = ', '.join(f'0x{x:08X}u' for x in [e] + res[e])
    L += [f'static const uint32_t g_pcs_{e:06X}[] = {{{pcs}}};',
          f'static const uint32_t g_sites_{e:06X}[] = {{{", ".join(f"0x{x:08X}u" for x in sites[e]) or "0u"}}};',
          f'static void natDry_{e:06X}(uint8_t *rdram, R5900Context *ctx) {{ ee1::DryEnv env{{rdram, ctx}}; {lot}::nat_{e:06X}(env, ctx); }}']
L.append('static const HFn g_hfns[] = {' + ', '.join(f'{{"{lot}", 0x{e:08X}u, g_pcs_{e:06X}, {1 + len(res[e])}, natDry_{e:06X}, eenatPlain_{e:06X}, g_sites_{e:06X}, {len(sites[e])}}}' for lot, e in natives) + ('' if natives else '{"none", 0u, nullptr, 0, nullptr, nullptr, nullptr, 0}') + '};')
L += [f'static constexpr int kHFns = {len(natives)};', '} // namespace eenat', '#endif']
open(os.path.join(a.out, 'eenat_all.inc'), 'w', encoding='utf-8', newline='\n').write('\n'.join(L) + '\n')
print(f'gen_all: lots {len(lots)}, natives {len(natives)}, plain {len(plain)}'
      + (f', tail {len(tail)} in {ntail} TUs ({len(tail_skipped)} left out)' if a.capture_tail else '') + f' -> {a.out}/eenat_all.inc')

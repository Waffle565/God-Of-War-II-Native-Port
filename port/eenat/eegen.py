#!/usr/bin/env python3
"""eenat-L00 (2026-12-24): the canonical converter of a plain generated function (port/output/sub_*.cpp) into an eenat
lot template (port/eenat/INTERFACE.md s. 2-3). From L09's l09gen.py (= L08's l08gen.py + BREAK -> env.brk + LQ / SQ
for 128-bit + FAST_READ8 / 16 and FAST_WRITE8 / 16 / 64); lots use this one instead of private copies.

What it does: guest GPRs become host locals (low 64 bits; the high halves stay in ctx; a 128-bit producer writes the
whole register into ctx at once and its low half into the local, EENAT_SETQ); memory goes through env (EENAT_RD / WR /
LQ / SQ, dry.h: env.rd / wr / lq / sq with the guest pc of the instruction, `ps2_gen_pc`, or kNoPc = 0 where the plain
code has none); before every dispatched call / break / return the locals are written back (`sync()`), and
reloaded after a call / break (`reload()`); a checkpoint is `env.checkpointq(cycles, sync)`, which writes them back only
when it is due (eenat-PERF: the quiet path stays in registers, as the recompiler's register locals); FPU, VU0, pc /
delay-slot bookkeeping stay verbatim on ctx. The templates are PS2_FORCEINLINE (inlined into their one real_ / natDry_
wrapper, so the env object is a local whose members stay in registers) and sync / reload are `[&]() EENAT_INL`
lambdas (dry.h: always_inline on GCC; an out-of-line lambda put every local on the stack, docs/ee-native-plan.md
"Console slowdown"). FAST_READn /
FAST_WRITEn (the plain code's statically-RAM accesses, no special-address check) become env.rd / wr with pc 0: the
same bytes for every RAM address; a special address would take the runtime path there (never seen; the dry check
treats FAST_* as READ / WRITE anyway).
The output is plain C++ text of the same shape as the generated function: an exact translation, not an optimisation.
Hand edits on top are allowed (the harness decides).

usage:
  python -I port/eenat/eegen.py <plain .cpp> <ADDR>                       one nat_<ADDR> template to stdout
  python -I port/eenat/eegen.py --lot l09 --out <file.inc> <ADDR> ...     a whole lot file (header, kDefaultOn = false,
                                                                          the templates, the EENAT_TABLE lines)
  python -I port/eenat/eegen.py --selftest                                every lots.csv function converts and no
                                                                          `runtime` / `rdram` / guest macro is left
  (EENAT_GEN = the plain generated code, default port/output)
Check what it wrote: bash port/eenat/harness.sh <lot> [--lots <dir>] --fuzz 100000 --replay <C0 captures> (cap.md)."""
import csv, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
GEN = os.environ.get('EENAT_GEN', os.path.join(HERE, '..', 'output'))
NAMES = ['zero', 'at', 'v0', 'v1', 'a0', 'a1', 'a2', 'a3', 't0', 't1', 't2', 't3', 't4', 't5', 't6', 't7',
         's0', 's1', 's2', 's3', 's4', 's5', 's6', 's7', 't8', 't9', 'k0', 'k1', 'gp', 'sp', 'fp', 'ra']
MACROS = {'GPR_U32', 'GPR_S32', 'GPR_U64', 'GPR_S64', 'GPR_VEC', 'SET_GPR_S32', 'SET_GPR_U32', 'SET_GPR_ZE32',
          'SET_GPR_U64', 'SET_GPR_S64', 'SET_GPR_VEC', 'READ8', 'READ16', 'READ32', 'READ64', 'READ128', 'WRITE8',
          'WRITE16', 'WRITE32', 'WRITE64', 'WRITE128', 'FAST_READ8', 'FAST_READ16', 'FAST_READ32', 'FAST_READ64',
          'FAST_READ128', 'FAST_WRITE8', 'FAST_WRITE16', 'FAST_WRITE32', 'FAST_WRITE64', 'FAST_WRITE128',
          'ps2TraceGuestWrite'}
TY = {'8': 'uint8_t', '16': 'uint16_t', '32': 'uint32_t', '64': 'uint64_t', '128': '__m128i'}
PAT = re.compile(r'\b(' + '|'.join(sorted(MACROS, key=len, reverse=True)) + r')\s*\(')


class Conv:
    def __init__(self):
        self.used, self.written = set(), set()

    @staticmethod
    def split_args(s, i):
        """s[i] == '(' -> (list of arg strings, index after ')')"""
        depth, args, cur, j = 0, [], '', i
        while True:
            c = s[j]
            if c == '"':
                k = s.index('"', j + 1)
                cur += s[j:k + 1]; j = k + 1; continue
            if c == '(':
                depth += 1
                if depth == 1: j += 1; continue
            elif c == ')':
                depth -= 1
                if depth == 0: args.append(cur); return args, j + 1
            elif c == ',' and depth == 1:
                args.append(cur); cur = ''; j += 1; continue
            cur += c; j += 1

    def xf(self, s):
        out, i = '', 0
        while True:
            m = PAT.search(s, i)
            if not m: return out + s[i:]
            out += s[i:m.start()]
            args, j = self.split_args(s, m.end() - 1)
            i = j
            out += self.expand(m.group(1), [a.strip() for a in args])

    def expand(self, name, a):
        if name.startswith('GPR_'):
            n = int(a[1])
            if n: self.used.add(n)
            v = NAMES[n]
            return {'GPR_U32': f'((uint32_t){v})' if n else '0u', 'GPR_S32': f'((int32_t)(uint32_t){v})' if n else '0',
                    'GPR_U64': v if n else '0ull', 'GPR_S64': f'((int64_t){v})' if n else '0ll',
                    'GPR_VEC': f'q128(ctx, {n}, {v})' if n else '_mm_setzero_si128()'}[name]
        if name.startswith('SET_GPR_'):
            n = int(a[1]); e = self.xf(a[2])
            if n == 0: return f'(void)({e})'
            self.used.add(n); self.written.add(n); v = NAMES[n]
            if name in ('SET_GPR_S32', 'SET_GPR_U32'): return f'{v} = s32((uint32_t)({e}))'
            if name == 'SET_GPR_ZE32': return f'{v} = (uint64_t)(uint32_t)({e})'
            if name in ('SET_GPR_U64', 'SET_GPR_S64'): return f'{v} = (uint64_t)(int64_t)({e})'
            return f'EENAT_SETQ({n}, {v}, {e})'
        if name == 'ps2TraceGuestWrite': return '(void)0'
        if name == 'FAST_READ128': return f'EENAT_LQ({self.xf(a[0])}, 0u)'
        if name == 'FAST_WRITE128': return f'EENAT_SQ({self.xf(a[0])}, {self.xf(a[1])}, 0u)'
        if name.startswith('FAST_READ'): return f'EENAT_RD({TY[name[9:]]}, {self.xf(a[0])}, 0u)'
        if name.startswith('FAST_WRITE'): return f'EENAT_WR({TY[name[10:]]}, {self.xf(a[0])}, {self.xf(a[1])}, 0u)'
        if name == 'READ128': return f'EENAT_LQ({self.xf(a[0])}, ps2_gen_pc)'  # READ128 clears the low 4 bits: lq does
        if name == 'WRITE128': return f'EENAT_SQ({self.xf(a[0])}, {self.xf(a[1])}, ps2_gen_pc)'
        if name.startswith('READ'): return f'EENAT_RD({TY[name[4:]]}, {self.xf(a[0])}, ps2_gen_pc)'
        if name.startswith('WRITE'): return f'EENAT_WR({TY[name[5:]]}, {self.xf(a[0])}, {self.xf(a[1])}, ps2_gen_pc)'
        raise SystemExit('eegen: unhandled ' + name)


HWREP = [('runtime->memory().eeTimerLoad(', 'env.hwread('), ('runtime->memory().eeTimerStore(', 'env.hwwrite(')]
OVF = 'runtime->SignalException(ctx, EXCEPTION_INTEGER_OVERFLOW);'


IDX = {n: i for i, n in enumerate(NAMES)}
WR_RE = re.compile(r'(?<![\w.>])(' + '|'.join(NAMES[1:]) + r') = (?!=)')
SETQ_RE = re.compile(r'EENAT_SETQ\(\d+, (\w+),')


def direct_target(t):
    """the generated function at the static call target `0x...u` (port/output file name), or None"""
    m = re.fullmatch(r'0x([0-9A-Fa-f]+)u', t)
    if not m: return None
    a = int(m.group(1), 16)
    p = [f for f in os.listdir(GEN) if re.fullmatch(rf'sub_00{a:06X}_0x[0-9a-f]+\.cpp', f)] if os.path.isdir(GEN) else []
    return p[0][:-4] if len(p) == 1 else None


def braces(s):
    """(closes, opens) of a line: the leading closes, then the net opens of the rest; literals and // comments skipped"""
    depth = mind = 0; q = 0
    while q < len(s):
        ch = s[q]
        if ch in '"\'':
            q += 1
            while q < len(s) and s[q] != ch: q += 2 if s[q] == '\\' else 1
        elif s.startswith('//', q): break
        elif ch == '{': depth += 1
        elif ch == '}': depth -= 1; mind = min(mind, depth)
        q += 1
    return -mind, depth - mind


def dirty_flush(res, written, path):
    """eenat-PERF: write back only the locals that may differ from ctx (as the recompiler's register locals,
    register_locals.cpp writeBackDirtyOnly): a forward dataflow over the lines. Clean after reload() (entry, call,
    break); dirty where a line assigns it (`v0 = ...`, EENAT_SETQ). Joins: a label = fall-through + every goto to it; a
    block's end = its end + its entry state. Every `sync();` / checkpointq becomes the stores of its dirty set; the
    memory slow path keeps the full `sync` (cold, and exact as well). Falls back to the full sync on anything it
    cannot follow (unbalanced braces, a goto to an unknown label)."""
    L = '\n'.join(res).split('\n')
    n = len(L)
    wr, lab, gos, cl, op, flush, rst = [], [], [], [], [], [], []
    bal = 0
    for s in L:
        st = s.strip()
        code = '' if st.startswith('//') else s
        w = {IDX[x] for x in WR_RE.findall(code)} | {IDX[x] for x in SETQ_RE.findall(code) if x in IDX}
        wr.append(w)
        m = re.match(r'\s*label_(\w+):', code)
        lab.append(m.group(1) if m else None)
        gos.append(re.findall(r'goto label_(\w+)', code))
        c, o = braces(code) if code else (0, 0)
        cl.append(c); op.append(o); bal += o - c
        flush.append('sync();' in code or 'checkpointq(' in code)
        rst.append(st in ('reload();', 'sync(); env.brk(); reload();'))  # an unconditional reload
    labels = {x for x in lab if x}
    if bal != 0 or any(g not in labels for gs in gos for g in gs):
        print(f'eegen: {os.path.basename(path)}: dirty write-back gave up (full sync)', file=sys.stderr)
        return res
    at, fl = {}, [frozenset()] * n
    for _ in range(256):
        stable, cur, stack = True, set(), []
        for k in range(n):
            if lab[k]: cur |= at.get(lab[k], set())
            for _c in range(cl[k]):
                if not stack: return res
                cur |= stack.pop()
            if flush[k]: fl[k] = frozenset(cur | wr[k])
            cur = set(wr[k]) if rst[k] else cur | wr[k]
            for g in gos[k]:
                old = at.setdefault(g, set())
                if not cur <= old: old |= cur; stable = False
            for _o in range(op[k]): stack.append(set(cur))
        if stable: break
    else:
        return res
    out = []
    for k, s in enumerate(L):
        if flush[k]:
            st = ' '.join(f'setLo(ctx, {r}, {NAMES[r]});' for r in sorted(fl[k] & set(written))) or '/* clean */'
            s = s.replace('sync();', st).replace(', sync))', f', [&]() EENAT_INL {{ {st} }}))')
        out.append(s)
    return out


def convert(path, addr, src=None):
    """the nat_<addr> template (text) of one plain generated file (or of `src`, its text)"""
    c = Conv()
    if src is None: src = open(path, encoding='utf-8').read()
    src = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER.*?#endif\n', '', src, flags=re.S)
    src = re.sub(r'#if defined\(PS2X_STRICT_RETURN_DIAGNOSTICS\).*?#else\n(.*?)#endif\n', r'\1', src, flags=re.S)
    body = src[src.index('{', src.index('void sub_')) + 1:src.rindex('}')]
    res, pend_reload, prev = [], False, ''
    for ln in body.split('\n'):
        st = ln.strip()
        if st in ('// NOP', ''): continue
        t = c.xf(ln)
        ind = re.match(r'\s*', t).group(0)
        for a_, b_ in HWREP: t = t.replace(a_, b_)  # EE timer registers: env.hwread / hwwrite (INTERFACE.md s. 3)
        if OVF in t: t = t.replace(OVF, '{ sync(); env.ovf(); reload(); }')  # integer-overflow exception (ADD / SUB ...)
        if 'runtime->dispatchGuestBranch' in t:
            m = re.search(r'runtime->dispatchGuestBranch\(rdram, ctx, (\w+), (\w+), (\w+), PS2Runtime::GuestBranchKind::(\w+), "([^"]*)"\)', t)
            if not m: raise SystemExit(f'eegen: {path}: unparsed dispatch: {st}')
            kind = m.group(4)
            if kind == 'DirectCall':
                # eenat-PERF: a static target that is a generated function: dispatchDirectCall with the function as an
                # immediate (as comb10's direct calls; no table / call-cache load); else the table path
                fn = direct_target(m.group(1))
                call = (f'env.callf({m.group(1)}, {m.group(2)}, {m.group(3)}, EENAT_DFN({fn}))' if fn
                        else f'env.call({m.group(1)}, {m.group(2)}, {m.group(3)})')
            elif kind == 'IndirectCall': call = f'env.callr({m.group(1)}, {m.group(2)}, {m.group(3)})'
            else: call = f'env.dispatch({m.group(1)}, {m.group(2)}, {m.group(3)}, PS2Runtime::GuestBranchKind::{kind}, "{m.group(5)}")'
            t = ind + 'sync();\n' + t[:m.start()] + call + t[m.end():]
            pend_reload = True
        elif 'runtime->handleBreak(rdram, ctx);' in t:
            t = ind + 'sync(); env.brk(); reload();'
        elif 'runtime->eeCheckpointDue' in t:
            # eenat-PERF: the locals are written back inside checkpointq, only when the checkpoint is due
            t, n = re.subn(r'runtime->eeCheckpointDue\((\w*)\)', lambda m: f'env.checkpointq({m.group(1) or "32u"}, sync)', t)
            if n != 1: raise SystemExit(f'eegen: {path}: unparsed checkpoint: {st}')
        elif pend_reload and re.match(r'\s*ctx->pc = 0x[0-9A-Fa-f]+u;$', t):
            t = t + '\n' + ind + 'reload();'
            pend_reload = False
        elif st == 'return;' and prev.strip() == 'ctx->pc = jumpTarget;':
            t = t.replace('return;', 'sync(); return;')
        if not st.startswith('//') and ('runtime' in t or 'rdram' in t):
            raise SystemExit(f'eegen: {path}: runtime contact left (no env member for it; INTERFACE.md s. 3): {st}')
        res.append(t)
        prev = ln
    if res and re.match(r'\s*ctx->pc = 0x[0-9A-Fa-f]+u;$', res[-1]):
        res.append('    sync();')  # the plain code falls off its end (fall-through exit after a delay-slot resume): locals back
    res = dirty_flush(res, c.written, path)
    regs = sorted(c.used)
    decl = ('    uint64_t ' + ', '.join(NAMES[n] for n in regs) + ';') if regs else ''
    rl = '    auto reload = [&]() EENAT_INL { ' + ' '.join(f'{NAMES[n]} = GPR_U64(ctx, {n});' for n in regs) + ' };'
    sy = '    auto sync = [&]() EENAT_INL { ' + ' '.join(f'setLo(ctx, {n}, {NAMES[n]});' for n in sorted(c.written)) + ' };'
    hdr = [f'// ---- 0x{addr} (port/eenat/eegen.py from {os.path.basename(path)})',
           f'template <class Env> static PS2_FORCEINLINE void nat_{addr}(Env &env, R5900Context *ctx)', '{', decl, rl, sy,
           '    constexpr uint32_t ps2_gen_pc = 0u; // kNoPc where the plain code has no ps2_gen_pc', '    reload();']
    out = '\n'.join(l for l in hdr if l) + '\n' + '\n'.join(res) + '\n}\n'
    for mname in MACROS:
        if re.search(r'\b' + mname + r'\s*\(', out.split('\n', 3)[3].replace('GPR_U64(ctx,', '')):
            raise SystemExit(f'eegen: {path}: macro {mname} left')
    return out


SELF_SRC = '''void sub_00100000_0x100000(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
{
    switch (ctx->pc) {
        case 0x10000cu: goto label_10000c;
        default: break;
    }
    ctx->pc = 0x100000u;
    SET_GPR_S32(ctx, 5, (int32_t)runtime->memory().eeTimerLoad(0x10000000u)); // MMIO: 0x10000000
    (void)runtime->memory().eeTimerStore(0x10000010u, GPR_U32(ctx, 5)); // MMIO: 0x10000010
    ctx->pc = 0x100008u;
    { uint32_t tmp; bool ov; SUB32_OV(GPR_U32(ctx, 0), GPR_U32(ctx, 15), tmp, ov); if (ov) runtime->SignalException(ctx, EXCEPTION_INTEGER_OVERFLOW); else SET_GPR_S32(ctx, 14, (int32_t)tmp); }
label_10000c:
    SET_GPR_S32(ctx, 29, (int32_t)ADD32(GPR_U32(ctx, 29), 16));
    ctx->pc = 0x100010u;
}
'''


def selfcases():
    """synthetic shapes: EE timer load / store, overflow exception, the fall-off-the-end exit after a delay-slot
    resume (T03 0x15C308: the final `ctx->pc = <end>;` needs a sync(), else the locals written there are lost)"""
    out = convert('selftest', '100000', SELF_SRC)
    need = ['env.hwread(0x10000000u)', 'env.hwwrite(0x10000010u, ((uint32_t)a1))',
            # eenat-PERF dirty-only write-back: a1 (set before) and t6 (the line's else branch, a superset) at the
            # overflow; at the end a1 / t6 (fall-through into the label) and sp
            'if (ov) { setLo(ctx, 5, a1); setLo(ctx, 14, t6); env.ovf(); reload(); } else t6 = s32(',
            '    ctx->pc = 0x100010u;\n    setLo(ctx, 5, a1); setLo(ctx, 14, t6); setLo(ctx, 29, sp);\n}\n']
    for x in need:
        if x not in out: raise SystemExit(f'eegen selftest: synthetic case lacks {x!r}:\n{out}')


def plain_file(addr):
    p = [f for f in os.listdir(GEN) if re.fullmatch(rf'sub_00{addr}_0x[0-9a-f]+\.cpp', f)]
    if len(p) != 1: raise SystemExit(f'eegen: no plain file for {addr} in {GEN}')
    return os.path.join(GEN, p[0])


def main():
    av = sys.argv[1:]
    if av and av[0] == '--selftest':
        rows = list(csv.DictReader(open(os.path.join(HERE, 'lots.csv'))))
        n = 0
        for r in rows:
            convert(plain_file(r['entry'][2:].upper()), r['entry'][2:].upper()); n += 1
        selfcases()
        print(f'eegen selftest: {n} of {len(rows)} lots.csv functions converted, no runtime contact / macro left; synthetic cases ok')
        print('  build check (one lot, needs the build lock): python -I port/eenat/eegen.py --lot l01 --out '
              'port/eenat/build/eegen_st/l01.inc 2813A8 13BEF8 14C610 && bash port/eenat/harness.sh l01 --lots '
              'port/eenat/build/eegen_st --fuzz 100000 --replay <C0 captures>')
        return
    if av and av[0] == '--lot':
        lot, out, addrs = av[1].lower(), av[3], [x.upper().replace('0X', '') for x in av[4:]]
        assert av[2] == '--out'
        parts = [f'// {lot}.inc - lot {lot.upper()}: generated by port/eenat/eegen.py --lot {lot} (exact translation of the plain',
                 '// generated functions; hand edits allowed, the harness decides). Notes / gaps: here.',
                 '#if defined(EENAT_CODE)', 'static constexpr bool kDefaultOn = false; // true only after INT + console check (plan s. 4.6)', '']
        parts += [convert(plain_file(a), a) for a in addrs]
        parts += ['#elif defined(EENAT_TABLE)'] + [f'EENAT_FN({a})' for a in addrs] + ['#endif']
        os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
        open(out, 'w', encoding='utf-8', newline='\n').write('\n'.join(parts) + '\n')
        print(f'eegen: {len(addrs)} functions -> {out}')
        return
    if len(av) == 2:
        sys.stdout.write(convert(av[0], av[1].upper()))
        return
    print(__doc__); sys.exit(2)


if __name__ == '__main__':
    main()

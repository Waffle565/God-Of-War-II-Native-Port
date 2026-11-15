#!/usr/bin/env python3
"""gow2-ee1: guest registers as C++ locals in a generated EE function (docs/ee-native.md "Register locals").

usage: python -I gprcache.py <generated sub_X.cpp> <out .inc>   (prints a one-line summary; exit 2 = not transformed)

The generated code keeps every guest register in R5900Context and writes / reads it on every instruction; the compiler
cannot keep them in host registers because every memory access has an out-of-line slow path that may write the context
(profile.md 15). This rewrites one function so that the GPRs (low 64 bits, plus the high 64 bits where the function
uses 128-bit GPR operations), the VU0 registers vf1..vf31, ACC and the FPU registers f0..f31 are locals:
  - loaded from ctx at entry (before the resume switch, so every entry point sees them);
  - written back (FLUSH) before every statement that hands `ctx` to anything (dispatchGuestBranch, eeCheckpointDue,
    syscalls, breaks, exceptions, MMI / FPU helpers) and before every return / the end of the function; reloaded
    (RELOAD) after it when it returns normally;
  - not flushed for the special-address slow path of a memory access: LoadN / StoreN read only ctx->pc (published as
    before) and their I/O models run no guest code (interrupts are taken at checkpoints / dispatch); only the address
    error exception (SignalException from LoadN / StoreN, never taken by a working game) and the I/O trace
    diagnostics would see stale registers;
  - a `return;` right after a failed dispatch / a due checkpoint does not flush (the context was flushed before the
    call and is authoritative after it).
Everything else (pc, delay-slot fields, hi / lo, fcr31, vu0 status / q / i, the memory macros' fast paths) is unchanged,
so the result is the same guest-visible state at every point the runtime can observe. The function is renamed
ee1Xf_<name>.
Anything the script does not understand leaves the function untransformed (exit 2)."""
import re, sys

src, out = sys.argv[1], sys.argv[2]
text = open(src).read()
m = re.search(r'^void (sub_[0-9A-Fa-f]+_0x[0-9a-f]+)\(uint8_t\* rdram, R5900Context\* ctx, PS2Runtime \*runtime\) \{\n', text, re.M)
if not m:
    print('skip: no function header'); sys.exit(2)
name = m.group(1)
head, body = text[:m.start()], text[m.end():]
# the function body ends at the last "}\n" of the file (one function per generated file)
end = body.rstrip().rfind('}')
body, tail = body[:end], body[end:]

def fail(why):
    print(f'skip {name}: {why}'); sys.exit(2)

gpr_lo, gpr_hi, vfs, fs = set(), set(), set(), set()
acc = 'ctx->vu0_acc' in body
for mm in re.finditer(r'\b(GPR_U32|GPR_S32|GPR_U64|GPR_S64|GPR_VEC|SET_GPR_U32|SET_GPR_S32|SET_GPR_ZE32|SET_GPR_U64|SET_GPR_S64|SET_GPR_VEC)\(ctx, (\d+)\b', body):
    r = int(mm.group(2))
    if r == 0: continue
    gpr_lo.add(r)
    if mm.group(1) in ('GPR_VEC', 'SET_GPR_VEC'): gpr_hi.add(r)
for mm in re.finditer(r'ctx->vu0_vf\[(\d+)\]', body):
    if int(mm.group(1)) != 0: vfs.add(int(mm.group(1)))
for mm in re.finditer(r'ctx->f\[(\d+)\]', body): fs.add(int(mm.group(1)))
if re.search(r'ctx->vu0_vf\[[^0-9]', body) or re.search(r'ctx->f\[[^0-9]', body) or re.search(r'ctx->r\[', body):
    fail('indexed register access')
if 'ctx->f_acc' in body: fail('f_acc')

# expressions
def rep_gpr(mm):
    fn, r = mm.group(1), int(mm.group(2))
    if r == 0: # $zero: reads are 0, writes are dropped (the macros never evaluate the value either)
        return {'GPR_U32': '((uint32_t)0', 'GPR_S32': '((int32_t)0', 'GPR_U64': '((uint64_t)0', 'GPR_S64': '((int64_t)0',
                'GPR_VEC': '(_mm_setzero_si128()'}.get(fn, 'EE1_SET_R0(0')
    return {'GPR_U32': f'((uint32_t)g{r}', 'GPR_S32': f'((int32_t)g{r}', 'GPR_U64': f'((uint64_t)g{r}',
            'GPR_S64': f'((int64_t)g{r}', 'GPR_VEC': f'(_mm_set_epi64x((long long)EE1_HI({r}), (long long)g{r})',
            'SET_GPR_U32': f'EE1_SET_S32(g{r}', 'SET_GPR_S32': f'EE1_SET_S32(g{r}', 'SET_GPR_ZE32': f'EE1_SET_ZE32(g{r}',
            'SET_GPR_U64': f'EE1_SET_U64(g{r}', 'SET_GPR_S64': f'EE1_SET_U64(g{r}', 'SET_GPR_VEC': f'EE1_SET_VEC(g{r}, {r}'}[fn]
# GPR_U32(ctx, 3) -> ((uint32_t)g3)   (the macro's closing paren stays; "(ctx, 3" -> "g3")
body2 = re.sub(r'\b(GPR_U32|GPR_S32|GPR_U64|GPR_S64|GPR_VEC|SET_GPR_U32|SET_GPR_S32|SET_GPR_ZE32|SET_GPR_U64|SET_GPR_S64|SET_GPR_VEC)\(ctx, (\d+)\b',
               rep_gpr, body)
body2 = re.sub(r'ctx->vu0_vf\[(\d+)\]', lambda mm: f'vf{mm.group(1)}' if mm.group(1) != '0' else mm.group(0), body2)
body2 = re.sub(r'ctx->f\[(\d+)\]', lambda mm: f'f{mm.group(1)}', body2)
body2 = body2.replace('ctx->vu0_acc', 'vacc')
# GPR_* that read a register get one ')' too many after "(uint32_t)gN" ... no: "GPR_U32(ctx, 3)" became "((uint32_t)g3)"

lines = body2.split('\n')
outl = []
i = 0
ctx_arg = re.compile(r'[(,]\s*ctx\s*[,)]')
def is_sync(l):
    s = l.strip()
    if s.startswith('//') or s.startswith('#'): return False
    # a due checkpoint may switch threads / run handlers on the context: a sync point although it gets no ctx
    return bool(ctx_arg.search(s)) or 'eeCheckpointDue(' in s
n_sync = n_ret = 0
while i < len(lines):
    l = lines[i]; s = l.strip()
    mc = re.match(r'\s*if \(runtime->eeCheckpointDue\((\d+u)\)\) \{$', l)
    if mc and i + 2 < len(lines) and lines[i + 1].strip() == 'return;' and lines[i + 2].strip() == '}':
        # the checkpoint's quiet fast path inline without touching the context (EeCheckpointClock::advanceQuiet);
        # only a full checkpoint flushes / reloads
        n_sync += 1
        outl += [f'    if (!ee1Quiet(runtime, {mc.group(1)})) {{', '    EE1_FLUSH();',
                 l, lines[i + 1], lines[i + 2], '    EE1_RELOAD();', '    }']
        i += 3; continue
    if is_sync(l):
        n_sync += 1
        outl.append('    EE1_FLUSH();')
        if s.endswith('{'):
            # if (!dispatch(...)) { return; }  /  if (checkpoint(...)) { return; }
            if i + 2 < len(lines) and lines[i + 1].strip() == 'return;' and lines[i + 2].strip() == '}':
                outl += [l, lines[i + 1], lines[i + 2], '    EE1_RELOAD();']
                i += 3; continue
            fail(f'sync block at line {i}: {s[:60]}')
        if not s.endswith(';'): fail(f'sync statement at line {i}: {s[:60]}')
        outl += [l, '    EE1_RELOAD();']
        i += 1; continue
    if s == 'return;':
        n_ret += 1
        outl += ['    EE1_FLUSH();', l]
        i += 1; continue
    if re.search(r'\breturn\b', s) and not s.startswith('//'): fail(f'other return at line {i}: {s[:60]}')
    outl.append(l); i += 1
outl.append('    EE1_FLUSH();')
body3 = '\n'.join(outl)
if re.search(r'\bctx->(r|vu0_vf|f)\[', body3.replace('ctx->vu0_vf[0]', '')): fail('register access left')

g = sorted(gpr_lo); h = sorted(gpr_hi); v = sorted(vfs); f = sorted(fs)
decl = []
for r in g: decl.append(f'uint64_t g{r} = GPR_U64(ctx, {r});')
for r in v: decl.append(f'__m128 vf{r} = ctx->vu0_vf[{r}];')
for r in f: decl.append(f'float f{r} = ctx->f[{r}];')
if acc: decl.append('__m128 vacc = ctx->vu0_acc;')
flush = [f'Ps2SetGprLow64Bits(ctx, {r}, g{r});' for r in g] + \
        [f'ctx->vu0_vf[{r}] = vf{r};' for r in v] + [f'ctx->f[{r}] = f{r};' for r in f] + (['ctx->vu0_acc = vacc;'] if acc else [])
reload = [f'g{r} = GPR_U64(ctx, {r});' for r in g] + \
         [f'vf{r} = ctx->vu0_vf[{r}];' for r in v] + [f'f{r} = ctx->f[{r}];' for r in f] + (['vacc = ctx->vu0_acc;'] if acc else [])
xname = 'ee1Xf_' + name
res = []
res.append(f'// gow2-ee1: {name} with guest registers as locals (port/ee1/gprcache.py from the generated file; do not edit)')
res.append('#pragma push_macro("EE1_FLUSH")\n#pragma push_macro("EE1_RELOAD")')
# the memory macros' READn are lambdas capturing by reference: register locals in their address would become
# address-taken (stack resident); here they are inline calls taking the address by value (gow2_ee_native.cpp ee1Rd,
# the macro's semantics)
RD = ['READ8', 'READ16', 'READ32', 'READ64', 'READ128']
res.append('#ifndef EE1_DRY_MACROS')
res += [f'#pragma push_macro("{r}")\n#undef {r}' for r in RD]
res += [f'#define {r}(a) ee1Rd<{t}>(rdram, ctx, runtime, (uint32_t)(a){m}, ps2_gen_pc)' for r, t, m in
        [('READ8', 'uint8_t', ''), ('READ16', 'uint16_t', ''), ('READ32', 'uint32_t', ''), ('READ64', 'uint64_t', ''),
         ('READ128', '__m128i', ' & ~0xFu')]]
res.append('#endif')
res.append('#undef EE1_FLUSH\n#undef EE1_RELOAD')
res.append('#define EE1_FLUSH() do { ' + ' '.join(flush) + ' } while (0)')
res.append('#define EE1_RELOAD() do { ' + ' '.join(reload) + ' } while (0)')
res.append(f'void {xname}(uint8_t* rdram, R5900Context* ctx, PS2Runtime *runtime) {{')
res.append('    ' + '\n    '.join(decl))
res.append(body3)
res.append('}')
res.append('#ifndef EE1_DRY_MACROS')
res += [f'#pragma pop_macro("{r}")' for r in reversed(RD)]
res.append('#endif')
res.append('#pragma pop_macro("EE1_RELOAD")\n#pragma pop_macro("EE1_FLUSH")')
open(out, 'w').write('\n'.join(res) + '\n')
print(f'ok {name}: gpr {len(g)} (128-bit {len(h)}) vf {len(v)} f {len(f)} acc {int(acc)} sync {n_sync} ret {n_ret}')

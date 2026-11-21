# gow2-hw1: more direct-hardware overrides (recompiler output with its generic register stores as direct calls).
import re

p = 'port/overrides/gow2_overrides.cpp'
s = open(p, newline='').read()
assert 'gow2MovieDisplaySet' not in s

FUNCS = [
    # name, address, comment, [(old, new)]
    ('gow2MovieDisplaySet', 0x2AA880,
     'the movie player\'s per-picture display setter (called from its VBlank code 0x2A9128): SMODE2 / DISPFB1 /\n'
     '    // DISPLAY1 through registers the recompiler did not resolve, as display-service calls',
     [('WRITE64(ADD32(GPR_U32(ctx, 2), 0), GPR_U64(ctx, 3)); }', 'runtime->memory().gsDisplayStore(0x12000020u, GPR_U64(ctx, 3)); /* direct: SMODE2 */ }', '0x2aa92cu'),
      ('WRITE64(ADD32(GPR_U32(ctx, 7), 0), GPR_U64(ctx, 2)); }', 'runtime->memory().gsDisplayStore(0x12000080u, GPR_U64(ctx, 2)); /* direct: DISPFB1 */ }', '0x2aa948u'),
      ('WRITE64(ADD32(GPR_U32(ctx, 6), 0), GPR_U64(ctx, 2)); }', 'runtime->memory().gsDisplayStore(0x120000A0u, GPR_U64(ctx, 2)); /* direct: DISPLAY1 */ }', '0x2aa950u')]),
    ('gow2MovieDisplayInit', 0x2A8C78,
     'the movie player\'s display set-up: one DISPFB2 store through a register address (checked like the\n'
     '    // recompiler\'s run-time MMIO form, the display service when it is a display register)',
     [('WRITE64(ADD32(GPR_U32(ctx, 5), 0), GPR_U64(ctx, 6)); }',
       '{ const uint32_t _a = ADD32(GPR_U32(ctx, 5), 0); if (PS2Memory::isGsDisplayRegister(_a)) runtime->memory().gsDisplayStore(_a, GPR_U64(ctx, 6)); else WRITE64(_a, GPR_U64(ctx, 6)); } /* direct: DISPFB2 */ }', '0x2a8d5cu')]),
    ('gow2GsHandlerInstall', 0x18A328,
     'vid\'s GS interrupt set-up (installs 0x18A278): CSR = 6 clears FINISH (and HSINT) before the handler runs',
     [('runtime->Store64(rdram, ctx, 0x12001000u, GPR_U64(ctx, 2));',
       'if (GPR_U64(ctx, 2) & 2u) runtime->memory().gsFinishAck(); // direct: CSR (FINISH acknowledge)', None)]),
    ('gow2DmaSetMode', 0x2AAE08,
     'the movie DMA helper that sets a channel\'s CHCR mode bits (its table 0x33E9D8) and D_SQWC: D_SQWC is not\n'
     '    // stored (the direct scratchpad calls take the interleave as arguments)',
     [('WRITE32(ADD32(GPR_U32(ctx, 11), 0), GPR_U32(ctx, 9)); }', '(void)0; /* direct: D_SQWC not needed */ }', '0x2aae3cu')]),
]

block = '\n#ifdef PS2X_DIRECT_HW\n'
installs = []
for name, addr, comment, reps in FUNCS:
    fname = 'port/output/sub_%08X_0x%x.cpp' % (addr, addr)
    gen = open(fname, newline='').read().replace('\r\n', '\n')
    body = gen[gen.index('void sub_%08X_0x%x(' % (addr, addr)):]
    body = body[body.index('{'):]
    body = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER\n    PS_LOG_ENTRY\("[^"]*"\);\n#endif\n', '', body)
    for old, new, pc in reps:
        if pc:
            # the store at that pc only
            pat = 'constexpr uint32_t ps2_gen_pc = %s; ' % pc
            line = [l for l in body.split('\n') if pat in l]
            assert len(line) == 1 and old in line[0], (name, pc, line)
            body = body.replace(line[0], line[0].replace(old, new))
        else:
            assert body.count(old) == 1, (name, old)
            body = body.replace(old, new)
    cases = re.findall(r'case (0x[0-9a-f]+)u:', body)
    body = '\n'.join(('    ' + l if l.strip() else l) for l in body.split('\n'))
    block += ('\n    // 0x%X: %s.\n    // The recompiler\'s output (src/runner/sub_%08X_0x%x.cpp) with that access as a direct call; registered for its\n'
              '    // entry and every resume pc. Regenerate it if the recompiler changes.\n'
              '    void %s(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)\n') % (addr, comment, addr, addr, name)
    block += body.rstrip() + '\n'
    installs.append((name, ['0x%08Xu' % addr] + ['0x%08Xu' % int(c, 16) for c in cases]))

block += '\n    void installDirectHardware2(PS2Runtime &runtime)\n    {\n'
for name, pcs in installs:
    block += '        for (const uint32_t address : {%s})\n            runtime.replaceFunction(address, %s);\n' % (', '.join(pcs), name)
block += '    }\n#endif\n'

anchor = '\n    void applyGow2Overrides(PS2Runtime &runtime)\n'
assert s.count(anchor) == 1
s = s.replace(anchor, block + anchor)
call = '        runtime.replaceFunction(0x0018A278u, gow2GsFinishHandler);\n'
assert s.count(call) == 1
s = s.replace(call, call + '        installDirectHardware2(runtime);\n')
open(p, 'w', newline='').write(s.replace('\r\n', '\n'))
print('ok', [(n, len(c)) for n, c in installs])

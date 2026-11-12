# gow2-hw4: VIF1 CHCR TTE set-up 0x14D0D8 as direct channel set-up calls, VIF0 boot chain 0x18AE28 as a direct chain.
# Run from the repo root; edits port/overrides/gow2_overrides.cpp (master), copy it to the ext runner afterwards.
import re
p = 'port/overrides/gow2_overrides.cpp'
s = open(p, newline='').read().replace('\r\n', '\n')
assert 'gow2Vif1TagTransferSetup' not in s

addr = 0x14D0D8
gen = open('port/output/sub_%08X_0x%x.cpp' % (addr, addr), newline='').read().replace('\r\n', '\n')
body = gen[gen.index('void sub_%08X_0x%x(' % (addr, addr)):]
body = body[body.index('{'):]
body = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER\n    PS_LOG_ENTRY\("[^"]*"\);\n#endif\n', '', body)
reps = [('0x14d130u', 'SET_GPR_S32(ctx, 2, (int32_t)READ32(ADD32(GPR_U32(ctx, 4), 0))); }',
         '{ const uint32_t _a = ADD32(GPR_U32(ctx, 4), 0); SET_GPR_S32(ctx, 2, (int32_t)(PS2Memory::isDirectConfigChannel(_a) ? runtime->memory().dmaDirectChannelConfig(_a) : READ32(_a))); } /* direct: CHCR set-up read */ }'),
        ('0x14d140u', 'WRITE32(ADD32(GPR_U32(ctx, 4), 0), GPR_U32(ctx, 2)); }',
         '{ const uint32_t _a = ADD32(GPR_U32(ctx, 4), 0); if (PS2Memory::isDirectConfigChannel(_a)) runtime->memory().dmaDirectSetChannelConfig(_a, GPR_U32(ctx, 2)); else WRITE32(_a, GPR_U32(ctx, 2)); } /* direct: CHCR set-up store */ }')]
for pc, old, new in reps:
    pat = 'constexpr uint32_t ps2_gen_pc = %s; ' % pc
    line = [l for l in body.split('\n') if pat in l]
    assert len(line) == 1 and old in line[0], (pc, line)
    body = body.replace(line[0], line[0].replace(old, new))
cases = re.findall(r'case (0x[0-9a-f]+)u:', body)
body = '\n'.join(('    ' + l if l.strip() else l) for l in body.split('\n'))

block = '''
#ifdef PS2X_DIRECT_HW
    // 0x14D0D8: the renderer's DMA set-up at boot (sceDmaReset, sceDmaGetChan 1 / 2 / 8 / 9 into 0x363FE0-0x363FEC):
    // VIF1 CHCR |= TTE (tag transfer: VIF1 chains send their tags' upper 64 bits) through the channel address it got
    // back, as the native service's channel set-up (dmaDirectChannelConfig / dmaDirectSetChannelConfig), not a CHCR.
    // The recompiler's output (src/runner/sub_0014D0D8_0x14d0d8.cpp) with those accesses as direct calls; registered for
    // its entry and every resume pc. Regenerate it if the recompiler changes.
    void gow2Vif1TagTransferSetup(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
''' + body.rstrip() + '''

    // 0x18AE28: the VIF0 chain at boot (tags at 0x2E8B00): VIF0 QWC = 0, TADR, D_CTRL = DMAE, D_STAT clear, CHCR = 0x145
    // (from memory, chain, TTE, STR), then a bc0f wait that the recompiled code never repeats. As the native service's
    // calls: set-up 0x45 (TTE) and the chain; the registers the code leaves behind are set as it leaves them.
    void gow2Vif0BootChain(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        (void)rdram;
        if (ctx->pc != 0x18AE74u)
        {
            runtime->memory().dmaDirectSetChannelConfig(0x10008000u, 0x145u);
            runtime->memory().dmaDirectChain(0x10008000u, 0x002E8B00u);
            SET_GPR_S32(ctx, 2, 0x145);
            SET_GPR_S32(ctx, 3, (int32_t)0x10008000u);
            SET_GPR_S32(ctx, 4, (int32_t)0x1000E020u);
            SET_GPR_S32(ctx, 5, 1);
        }
        ctx->pc = GPR_U32(ctx, 31);
    }

    void installDirectHardware3(PS2Runtime &runtime)
    {
        // GOW_DIRECT_DMACFG=0: the boot DMA set-up (VIF1 TTE, VIF0 chain) on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_DMACFG"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_DMACFG=0: boot VIF1 / VIF0 DMA set-up on the register path\\n");
            return;
        }
        for (const uint32_t address : {%s})
            runtime.replaceFunction(address, gow2Vif1TagTransferSetup);
        for (const uint32_t address : {0x0018AE28u, 0x0018AE74u})
            runtime.replaceFunction(address, gow2Vif0BootChain);
    }
#endif
''' % ', '.join(['0x%08Xu' % addr] + ['0x%08Xu' % int(c, 16) for c in cases])

anchor = '\n    void applyGow2Overrides(PS2Runtime &runtime)\n'
assert s.count(anchor) == 1
s = s.replace(anchor, block + anchor)
call = '        installDirectHardware2(runtime);\n'
assert s.count(call) == 1
s = s.replace(call, call + '        installDirectHardware3(runtime);\n')
decl = '    void installDirectHardware2(PS2Runtime &runtime); // below\n'
assert s.count(decl) == 1
s = s.replace(decl, decl + '    void installDirectHardware3(PS2Runtime &runtime); // below\n')
open(p, 'w', newline='').write(s)
print('ok', cases)

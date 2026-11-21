# gow2-hw1: adds the direct-hardware overrides to port/overrides/gow2_overrides.cpp (run once).
import re

p = 'port/overrides/gow2_overrides.cpp'
s = open(p, newline='').read()
assert 'gow2GsFinishHandler' not in s

gen = open('port/output/sub_0018A278_0x18a278.cpp', newline='').read()
body = gen[gen.index('void sub_0018A278_0x18a278('):]
body = body[body.index('{'):]
body = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER\n    PS_LOG_ENTRY\("sub_0018A278_0x18a278"\);\n#endif\n', '', body)
n1 = body.count('runtime->memory().gsStatusLoad()')
n2 = body.count('runtime->Store64(rdram, ctx, 0x12001000u, GPR_U64(ctx, 3));')
assert n1 == 1 and n2 == 1, (n1, n2)
body = body.replace('runtime->memory().gsStatusLoad()',
                    '(runtime->memory().gsFinishPending() ? 2ull : 0ull) /* direct: CSR & FINISH */')
body = body.replace('runtime->Store64(rdram, ctx, 0x12001000u, GPR_U64(ctx, 3));',
                    'if (GPR_U64(ctx, 3) & 2u) runtime->memory().gsFinishAck(); // direct: CSR = FINISH (acknowledge)')
body = '\n'.join(('    ' + l if l.strip() else l) for l in body.split('\n'))

block = '''
#ifdef PS2X_DIRECT_HW
    // ---- direct native hardware calls (gow2-hw1, docs/iop-native.md "Hardware-access inventory") ----
    // Library helpers that program the DMAC / GS CSR through registers known only at run time, replaced by calls of the
    // runtime's native services with the values they would have stored (no channel / CSR register written or read).
    // GOW_DIRECT_HW=0: the recompiled helpers (register path) as the oracle.

    // Movie player DMA helpers (Sony's movie sample library): channel table 0x2D9340 (VIF0 ... toSPR), per-channel
    // CHCR mode table 0x33E9D8. The address fix-up is theirs: KSEG / uncached aliases to physical, scratchpad
    // (0x70000000) to bit 31.
    uint32_t gow2DmaAddress(uint32_t address)
    {
        address &= 0xCFFFFFFFu;
        return (address & 0xC0000000u) ? address + 0x40000000u : address;
    }

    PS2Runtime::RecompiledFunction g_dmaSendNormalOriginal = nullptr, g_dmaSendChainOriginal = nullptr;

    // 0x2AAE50 (channel, madr, qwc): MADR, QWC, D_STAT clear, CHCR = mode | STR. Used for the IPU channels (3, 4).
    void gow2DmaSendNormal(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const uint32_t channel = GPR_U32(ctx, 4);
        const uint32_t base = FAST_READ32(0x2D9340u + 4u * channel);
        if (base < 0x10008000u || base > 0x1000B400u)
            return g_dmaSendNormalOriginal(rdram, ctx, runtime); // not a VIF / GIF / IPU channel: as recompiled
        runtime->memory().dmaDirectNormal(base, gow2DmaAddress(GPR_U32(ctx, 5)), GPR_U32(ctx, 6));
        returnTo(ctx, FAST_READ32(0x33E9D8u + 4u * channel) | 0x100u);
    }

    // 0x2AAEC8 (channel, tag address): TADR, QWC = 0, D_STAT clear, CHCR = mode, source chain | STR. The movie's
    // picture packets on VIF1 (1) and GIF (2).
    void gow2DmaSendChain(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        const uint32_t channel = GPR_U32(ctx, 4);
        const uint32_t base = FAST_READ32(0x2D9340u + 4u * channel);
        if (base < 0x10008000u || base > 0x1000B400u)
            return g_dmaSendChainOriginal(rdram, ctx, runtime);
        runtime->memory().dmaDirectChain(base, gow2DmaAddress(GPR_U32(ctx, 5)));
        returnTo(ctx, (FAST_READ32(0x33E9D8u + 4u * channel) & 0xFFFFFFF3u) | 0x104u);
    }

    // 0x1901E8 (src, dst, skip bytes, block bytes, bytes): RAM -> scratchpad 0 in interleave mode (D_SQWC = skip/16 |
    // block/16 << 16), then scratchpad 0 -> RAM normal; waits for both (the movie sound deinterleaves its ADPCM
    // channels this way, docs/fmv.md).
    void gow2ScratchpadCopy(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        (void)rdram;
        const uint32_t sqwc = (GPR_U32(ctx, 6) >> 4) | ((GPR_U32(ctx, 7) >> 4) << 16);
        const uint32_t qwc = GPR_U32(ctx, 8) >> 4;
        runtime->memory().scratchpadDirect(false, GPR_U32(ctx, 4), 0u, qwc, sqwc & 0xFFu, (sqwc >> 16) & 0xFFu);
        runtime->memory().scratchpadDirect(true, GPR_U32(ctx, 5), 0u, qwc, 0u, 0u);
        returnTo(ctx, 0u);
    }

    // 0x18A278: the GS interrupt handler (vid). The recompiler's output (src/runner/sub_0018A278_0x18a278.cpp) with its
    // two hardware accesses as direct calls: the CSR load (only FINISH is tested) and the CSR store that acknowledges
    // FINISH. Regenerate it if the recompiler changes.
    void gow2GsFinishHandler(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
''' + body.rstrip() + '''

    void installDirectHardware(PS2Runtime &runtime)
    {
        if (const char *v = std::getenv("GOW_DIRECT_HW"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_HW=0: movie DMA / scratchpad / FINISH helpers on the register path\\n");
            return;
        }
        g_dmaSendNormalOriginal = runtime.lookupFunction(0x002AAE50u);
        g_dmaSendChainOriginal = runtime.lookupFunction(0x002AAEC8u);
        if (g_dmaSendNormalOriginal && g_dmaSendChainOriginal)
        {
            runtime.replaceFunction(0x002AAE50u, gow2DmaSendNormal);
            runtime.replaceFunction(0x002AAEC8u, gow2DmaSendChain);
        }
        runtime.replaceFunction(0x001901E8u, gow2ScratchpadCopy);
        runtime.replaceFunction(0x0018A278u, gow2GsFinishHandler);
    }
#endif
'''

anchor = '\n    void applyGow2Overrides(PS2Runtime &runtime)\n'
assert s.count(anchor) == 1
s = s.replace(anchor, block + anchor)
call_anchor = '        runtime.replaceFunction(0x002B8100u, gow2VibSetActParam);\n'
assert s.count(call_anchor) == 1
s = s.replace(call_anchor, call_anchor + '#ifdef PS2X_DIRECT_HW\n        installDirectHardware(runtime);\n#endif\n')
open(p, 'w', newline='').write(s)
print('ok', len(body.split('\n')), 'handler lines')

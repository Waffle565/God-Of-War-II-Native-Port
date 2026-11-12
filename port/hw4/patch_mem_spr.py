# gow2-hw4: scratchpad copies on explicit values (scratchpadNormalCopy / scratchpadChainCopy) + scratchpadDirectStart.
# Run in ext/PS2Recomp-gstex/ps2xRuntime.
p = 'include/runtime/ps2_memory.h'
s = open(p, newline='').read(); nl = '\r\n' if '\r\n' in s else '\n'; s = s.replace('\r\n', '\n')
a = '    bool processScratchpadChain(uint32_t channelBase, uint32_t chcr); // GOW-Port\n'
assert s.count(a) == 1
s = s.replace(a, a + '''    // The scratchpad copies themselves, on explicit values (the register latch above and scratchpadDirectStart share them).
    struct SprChainState
    {
        uint32_t chcr, sadr, madr, tadr, asr[2];
    };
    bool scratchpadNormalCopy(bool fromScratchpad, uint32_t madr, uint32_t sadr, uint32_t qwc);
    void scratchpadChainCopy(bool fromScratchpad, SprChainState &state);
''')
a = '''    bool scratchpadDirect(bool fromScratchpad, uint32_t madr, uint32_t sadr, uint32_t qwc, uint32_t skip,
                          uint32_t transfer);
'''
assert s.count(a) == 1
s = s.replace(a, a + '''    // A scratchpad transfer as a CHCR store with STR starts it (the game engine's copies, whose MADR / QWC / SADR stores
    // are constant-address sites): normal mode (madr, sadr, qwc) or, fromSPR, the destination chain (tags in the
    // scratchpad at sadr). Nothing happens without STR. Queues the channel's DMA-end handler. False when nothing ran.
    bool scratchpadDirectStart(bool fromScratchpad, uint32_t chcr, uint32_t madr, uint32_t sadr, uint32_t qwc);
''')
open(p, 'w', newline='').write(s.replace('\n', nl))

p = 'src/lib/ps2_memory.cpp'
s = open(p, newline='').read(); nl = '\r\n' if '\r\n' in s else '\n'; s = s.replace('\r\n', '\n')
# ---- normal mode: core on explicit values
head = ('    const uint32_t qwc = m_ioRegisters[channelBase + 0x20u] & 0xFFFFu;\n    const uint32_t byteCount = qwc * 16u;\n'
        '    const uint32_t originalMadr = m_ioRegisters[channelBase + 0x10u] & 0x7FFFFFF0u;\n'
        '    const uint32_t originalSadr = m_ioRegisters[channelBase + 0x80u] & 0x3FF0u;\n')
i = s.index(head)
j = s.index('    m_ioRegisters[channelBase + 0x10u] = (originalMadr + byteCount) & 0x7FFFFFF0u;\n', i)
core = s[i:j]
s = s[:i] + head + ('    const bool fromScratchpad = channelBase == kSprFromChannel;\n'
                    '    if (!scratchpadNormalCopy(fromScratchpad, originalMadr, originalSadr, qwc))\n        return false;\n\n') + s[j:]
core = core.replace(head, '    qwc &= 0xFFFFu;\n    const uint32_t byteCount = qwc * 16u;\n'
                    '    const uint32_t originalMadr = madr & 0x7FFFFFF0u;\n    const uint32_t originalSadr = sadr & 0x3FF0u;\n')
core = core.replace('    const bool fromScratchpad = channelBase == kSprFromChannel;\n', '')
assert 'm_ioRegisters' not in core and 'channelBase' not in core, core
corefn = ('bool PS2Memory::scratchpadNormalCopy(bool fromScratchpad, uint32_t madr, uint32_t sadr, uint32_t qwc)\n{\n'
          + core.rstrip() + '\n    return true;\n}\n\n')

# ---- chain: core on a state struct
i = s.index('bool PS2Memory::processScratchpadChain(uint32_t channelBase, uint32_t chcr)\n{\n')
j = s.index('\n}\n', i) + 3
old = s[i:j]
body = old[old.index('{\n') + 2:]
loop = body[body.index('    auto copyToSpr'):body.index('    // GOW-Port (kx1, from KIexster')]
a = ('        uint32_t tadr = m_ioRegisters[channelBase + 0x30u];\n        uint32_t asp = (chcr >> 4u) & 0x3u;\n'
     '        uint32_t asr[2] = {m_ioRegisters[channelBase + 0x40u], m_ioRegisters[channelBase + 0x50u]};\n')
assert loop.count(a) == 1
loop = loop.replace(a, '        uint32_t &tadr = state.tadr;\n        uint32_t asp = (chcr >> 4u) & 0x3u;\n        uint32_t *asr = state.asr;\n')
a = ('        m_ioRegisters[channelBase + 0x30u] = tadr;\n        m_ioRegisters[channelBase + 0x40u] = asr[0];\n'
     '        m_ioRegisters[channelBase + 0x50u] = asr[1];\n')
assert loop.count(a) == 1
loop = loop.replace(a, '')
assert 'm_ioRegisters' not in loop and 'channelBase' not in loop, loop
chainfn = ('void PS2Memory::scratchpadChainCopy(bool fromScratchpad, SprChainState &state)\n{\n'
           '    static constexpr int kMaxTags = 1 << 16;\n'
           '    uint32_t &chcr = state.chcr;\n'
           '    const bool tieEnabled = (chcr & (1u << 7)) != 0u;\n'
           '    uint32_t &sadr = state.sadr;\n'
           '    uint32_t &madr = state.madr;\n'
           '    uint32_t lastTagUpper = (chcr >> 16u) & 0xFFFFu;\n'
           + loop +
           '    // the CHCR as the DMAC leaves it: the configuration (mode, direction, ASP, TTE / TIE) without STR, and the\n'
           '    // last tag\'s upper half\n'
           '    chcr = (chcr & 0x0000FEFFu) | (lastTagUpper << 16u);\n}\n\n')
newchain = ('bool PS2Memory::processScratchpadChain(uint32_t channelBase, uint32_t chcr)\n{\n'
            '    static constexpr uint32_t kSprFromChannel = 0x1000D000u;\n'
            '    const bool fromScratchpad = channelBase == kSprFromChannel;\n'
            '    SprChainState state{chcr, m_ioRegisters[channelBase + 0x80u] & 0x3FF0u, m_ioRegisters[channelBase + 0x10u] & 0x7FFFFFF0u,\n'
            '                        m_ioRegisters[channelBase + 0x30u], {m_ioRegisters[channelBase + 0x40u], m_ioRegisters[channelBase + 0x50u]}};\n'
            '    scratchpadChainCopy(fromScratchpad, state);\n'
            '    if (!fromScratchpad)\n    {\n'
            '        m_ioRegisters[channelBase + 0x30u] = state.tadr;\n'
            '        m_ioRegisters[channelBase + 0x40u] = state.asr[0];\n'
            '        m_ioRegisters[channelBase + 0x50u] = state.asr[1];\n    }\n'
            '    // GOW-Port (kx1, from KIexster ps2recomp-spr-cadena-str): 0xFEFF keeps the configuration (mode, direction, ASP,\n'
            '    // TTE/TIE) but not STR (bit 8). The CHCR store already cleared STR in what it latched (the transfer is done when the\n'
            '    // store returns), but the original CHCR arrives here and set it again: a loop polling STR would never leave.\n'
            '    m_ioRegisters[channelBase + 0x00u] = state.chcr;\n'
            '    m_ioRegisters[channelBase + 0x10u] = state.madr & 0x7FFFFFF0u;\n'
            '    m_ioRegisters[channelBase + 0x20u] = 0u;\n'
            '    m_ioRegisters[channelBase + 0x80u] = state.sadr & 0x3FF0u;\n'
            '    queueCompletedDmacCause(fromScratchpad ? 8u : 9u);\n    return true;\n}\n')
direct = r'''
bool PS2Memory::scratchpadDirectStart(bool fromScratchpad, uint32_t chcr, uint32_t madr, uint32_t sadr, uint32_t qwc)
{
    if ((chcr & 0x100u) == 0u)
        return false; // no STR: a set-up store, nothing to run
    if (g_ioHistNative)
        ps2IoHistNative(fromScratchpad ? "sprFromS" : "sprToS", fromScratchpad ? 0x1000D000u : 0x1000D400u, 0u);
    m_dmaStartCount.fetch_add(1, std::memory_order_relaxed);
    const uint32_t mode = (chcr >> 2u) & 0x3u;
    if (mode == 0u)
    {
        if (!scratchpadNormalCopy(fromScratchpad, madr, sadr, qwc))
            return false;
    }
    else if (mode == 1u && fromScratchpad)
    {
        SprChainState state{chcr, sadr & 0x3FF0u, madr & 0x7FFFFFF0u, 0u, {0u, 0u}};
        scratchpadChainCopy(true, state);
    }
    else
    {
        static unsigned reports = 0u;
        if (++reports <= 20u)
            std::fprintf(stderr, "[dma] direct SPR %s mode %u not handled (chcr=%08x)\n", fromScratchpad ? "fromSPR" : "toSPR",
                         mode, chcr);
        return false;
    }
    queueCompletedDmacCause(fromScratchpad ? 8u : 9u);
    return true;
}
'''
s = s[:i] + corefn + chainfn + newchain + direct + s[j:]
open(p, 'w', newline='').write(s.replace('\n', nl))
print('ok')

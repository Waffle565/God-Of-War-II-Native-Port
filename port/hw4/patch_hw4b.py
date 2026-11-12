# gow2-hw4: the game engine's scratchpad copies (constant-address MADR / QWC / SADR / D_STAT / CHCR stores) as one
# scratchpadDirectStart call each. Run from the repo root; edits port/overrides/gow2_overrides.cpp (master).
import re
p = 'port/overrides/gow2_overrides.cpp'
s = open(p, newline='', encoding='utf-8').read().replace('\r\n', '\n')
assert 'gow2SprEngine' not in s

SITES = [  # address, comment
    (0x101808, 'toSPR normal copy'),
    (0x118FE0, 'toSPR normal copy'),
    (0x119960, 'toSPR normal copy'),
    (0x12B930, 'toSPR normal copy'),
    (0x167048, 'fromSPR destination chain (tags in the scratchpad)'),
    (0x168290, 'fromSPR destination chain (tags in the scratchpad)'),
]
STORE = re.compile(r'\(void\)runtime->memory\(\)\.eeDmaStore\(0x(1000[DE][0-9A-F]{3})u, GPR_U32\(ctx, (\d+)\)\); // MMIO: 0x[0-9a-f]+')
REGNAME = {0x00: 'CHCR', 0x10: 'MADR', 0x20: 'QWC', 0x80: 'SADR'}

block = '''
#ifdef PS2X_DIRECT_HW
    // GOW_SPR_CHECK=1: the overrides below also latch MADR / QWC / SADR as the register path did and
    // scratchpadDirectStart compares its arguments with them (PS2Memory::sprCheckReport).
    static const bool g_gow2SprCheck = std::getenv("GOW_SPR_CHECK") != nullptr;
'''
installs = []
for addr, comment in SITES:
    gen = open('port/output/sub_%08X_0x%x.cpp' % (addr, addr), newline='', encoding='utf-8').read().replace('\r\n', '\n')
    body = gen[gen.index('void sub_%08X_0x%x(' % (addr, addr)):]
    body = body[body.index('{'):]
    body = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER\n    PS_LOG_ENTRY\("[^"]*"\);\n#endif\n', '', body)
    lines = body.split('\n')
    idx = [k for k, l in enumerate(lines) if STORE.search(l)]
    assert idx, addr
    first, last = idx[0], idx[-1]
    regs = {}
    channel = None
    for k in idx:
        m = STORE.search(lines[k])
        a, r = int(m.group(1), 16), int(m.group(2))
        if a == 0x1000E010:
            lines[k] = lines[k].replace(m.group(0), '/* direct: D_STAT clear not needed */')
            continue
        ch, off = a & 0xFFFFFF00, a & 0xFF
        assert ch in (0x1000D000, 0x1000D400) and off in REGNAME, (addr, hex(a))
        assert channel in (None, ch), addr
        channel = ch
        regs[REGNAME[off]] = (r, k)
        if off != 0:
            lines[k] = lines[k].replace(m.group(0), 'if (g_gow2SprCheck) %s /* direct: %s in the start call below (latched only for GOW_SPR_CHECK) */' % (m.group(0).split(' //')[0], REGNAME[off]))
    assert set(regs) >= {'CHCR', 'SADR'} and regs['CHCR'][1] == last, (addr, regs)
    # the registers that carry MADR / QWC / SADR must be unchanged from their store to the CHCR store
    for name, (r, k) in regs.items():
        if name == 'CHCR' or r == 0:
            continue
        for l in lines[k + 1:last]:
            assert not re.search(r'SET_GPR_\w+\(ctx, %d,' % r, l), (addr, name, l)
            assert 'dispatchGuestBranch' not in l and 'return;' not in l, (addr, l)
    arg = lambda n: 'GPR_U32(ctx, %d)' % regs[n][0] if n in regs else '0u'
    m = STORE.search(lines[last])
    lines[last] = lines[last].replace(m.group(0), '(void)runtime->memory().scratchpadDirectStart(%s, %s, %s, %s, %s); // direct: %s' % (
        'true' if channel == 0x1000D000 else 'false', arg('CHCR'), arg('MADR'), arg('SADR'), arg('QWC'),
        'fromSPR' if channel == 0x1000D000 else 'toSPR'))
    body = '\n'.join(lines)
    assert body.count('eeDmaStore') == body.count('if (g_gow2SprCheck)') and 'eeDmaLoad' not in body, addr
    cases = re.findall(r'case (0x[0-9a-f]+)u:', body)
    body = '\n'.join(('    ' + l if l.strip() else l) for l in body.split('\n'))
    name = 'gow2SprEngine%X' % addr
    block += ('\n    // 0x%X: the engine\'s %s through constant-address DMA register stores, as one scratchpadDirectStart.\n'
              '    // The recompiler\'s output (src/runner/sub_%08X_0x%x.cpp) with those stores replaced; registered for its\n'
              '    // entry and every resume pc. Regenerate it if the recompiler changes.\n'
              '    void %s(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)\n') % (addr, comment, addr, addr, name)
    block += body.rstrip() + '\n'
    installs.append((name, ['0x%08Xu' % addr] + ['0x%08Xu' % int(c, 16) for c in cases]))

block += r'''
    void installDirectHardware4(PS2Runtime &runtime)
    {
        // GOW_DIRECT_SPR=0: the engine's scratchpad copies on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_SPR"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_SPR=0: engine scratchpad copies on the register path\n");
            return;
        }
'''
for name, pcs in installs:
    block += '        for (const uint32_t address : {%s})\n            runtime.replaceFunction(address, %s);\n' % (', '.join(pcs), name)
block += '    }\n#endif\n'

anchor = '\n    void applyGow2Overrides(PS2Runtime &runtime)\n'
assert s.count(anchor) == 1
s = s.replace(anchor, block + anchor)
call = '        installDirectHardware3(runtime);\n'
assert s.count(call) == 1
s = s.replace(call, call + '        installDirectHardware4(runtime);\n')
decl = '    void installDirectHardware3(PS2Runtime &runtime); // below\n'
assert s.count(decl) == 1
s = s.replace(decl, decl + '    void installDirectHardware4(PS2Runtime &runtime); // below\n')
open(p, 'w', newline='', encoding='utf-8').write(s)
print('ok', [(n, len(c)) for n, c in installs])

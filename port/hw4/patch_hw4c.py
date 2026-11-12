# gow2-hw4: the movie player's IPU channel accesses (0x191CA0 stop, 0x192BA8 busy test) without the DMA registers.
# Run from the repo root after patch_hw4a/b; edits port/overrides/gow2_overrides.cpp (master).
import re
p = 'port/overrides/gow2_overrides.cpp'
s = open(p, newline='', encoding='utf-8').read().replace('\r\n', '\n')
assert 'gow2MovieIpuStop' not in s

STORE = re.compile(r'\(void\)runtime->memory\(\)\.eeDmaStore\(0x(1000[BF][0-9A-F]{3})u, GPR_U32\(ctx, \d+\)\); // MMIO: 0x[0-9a-f]+')
LOAD = 'SET_GPR_S32(ctx, 2, (int32_t)runtime->memory().eeDmaLoad(0x1000B400u)); // MMIO: 0x1000b400'
NAMES = {0x1000F590: 'D_ENABLEW', 0x1000B000: 'IPU_FROM CHCR', 0x1000B020: 'IPU_FROM QWC', 0x1000B400: 'IPU_TO CHCR',
         0x1000B420: 'IPU_TO QWC'}

FUNCS = [
    ('gow2MovieIpuStop', 0x191CA0,
     'the movie decoder\'s IPU stop (D_ENABLEW suspend, IPU_FROM / IPU_TO CHCR and QWC = 0, resume): the native MPEG\n'
     '    // decoder runs no IPU transfer and DMA is never suspended, so there is nothing to stop'),
    ('gow2MovieIpuBusy', 0x192BA8,
     'the movie decoder\'s feed step tests IPU_TO CHCR.STR (a transfer still running): native transfers are complete\n'
     '    // when started, so STR is never set (the register path returned the latched CHCR, STR cleared)'),
]

block = '\n#ifdef PS2X_DIRECT_HW\n'
installs = []
for name, addr, comment in FUNCS:
    gen = open('port/output/sub_%08X_0x%x.cpp' % (addr, addr), newline='', encoding='utf-8').read().replace('\r\n', '\n')
    body = gen[gen.index('void sub_%08X_0x%x(' % (addr, addr)):]
    body = body[body.index('{'):]
    body = re.sub(r'#ifdef PS2_FUNCTION_LOG_TRACKER\n    PS_LOG_ENTRY\("[^"]*"\);\n#endif\n', '', body)
    n = 0
    for m in list(STORE.finditer(body)):
        body = body.replace(m.group(0), '/* direct: %s store not needed */' % NAMES[int(m.group(1), 16)], 1)
        n += 1
    if LOAD in body:
        assert body.count(LOAD) == 1
        body = body.replace(LOAD, 'SET_GPR_S32(ctx, 2, 0); // direct: IPU_TO CHCR, STR never set')
        n += 1
    assert n and 'eeDma' not in body, (name, n)
    cases = re.findall(r'case (0x[0-9a-f]+)u:', body)
    body = '\n'.join(('    ' + l if l.strip() else l) for l in body.split('\n'))
    block += ('\n    // 0x%X: %s.\n    // The recompiler\'s output (src/runner/sub_%08X_0x%x.cpp) with those accesses replaced; registered for its\n'
              '    // entry and every resume pc. Regenerate it if the recompiler changes.\n'
              '    void %s(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)\n') % (addr, comment, addr, addr, name)
    block += body.rstrip() + '\n'
    installs.append((name, ['0x%08Xu' % addr] + ['0x%08Xu' % int(c, 16) for c in cases]))
    print(name, n, 'accesses,', len(cases), 'resume pcs')

block += r'''
    void installDirectHardware5(PS2Runtime &runtime)
    {
        // GOW_DIRECT_IPU=0: the movie decoder's IPU channel stop / busy test on the register path (oracle)
        if (const char *v = std::getenv("GOW_DIRECT_IPU"); v && v[0] == '0')
        {
            std::fprintf(stderr, "[gow2-hw] GOW_DIRECT_IPU=0: movie IPU channel stop / busy test on the register path\n");
            return;
        }
'''
for name, pcs in installs:
    block += '        for (const uint32_t address : {%s})\n            runtime.replaceFunction(address, %s);\n' % (', '.join(pcs), name)
block += '    }\n#endif\n'

anchor = '\n    void applyGow2Overrides(PS2Runtime &runtime)\n'
assert s.count(anchor) == 1
s = s.replace(anchor, block + anchor)
call = '        installDirectHardware4(runtime);\n'
assert s.count(call) == 1
s = s.replace(call, call + '        installDirectHardware5(runtime);\n')
decl = '    void installDirectHardware4(PS2Runtime &runtime); // below\n'
assert s.count(decl) == 1
s = s.replace(decl, decl + '    void installDirectHardware5(PS2Runtime &runtime); // below\n')
open(p, 'w', newline='', encoding='utf-8').write(s)
print('ok')

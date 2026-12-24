# upper-bound bench variants of an eegen lot: crude, NOT exact (timing only). relax.py <in> <out> <flags a/b/c>
import re, sys
src, dst, fl = sys.argv[1], sys.argv[2], sys.argv[3]
L = open(src).read().split('\n')
out = []
HDR = r'''
#define EENAT_RDS(T, a, pc) ([&]() -> T { T _v; std::memcpy(&_v, env.rdram + (uint32_t)(a), sizeof(T)); return _v; }())
#define EENAT_WRS(T, a, v, pc) do { T _v = (T)(v); std::memcpy(env.rdram + (uint32_t)(a), &_v, sizeof(T)); } while (0)
#define EENAT_LQS(a, pc) EENAT_RDS(__m128i, ((uint32_t)(a)) & ~0xFu, pc)
#define EENAT_SQS(a, v, pc) EENAT_WRS(__m128i, ((uint32_t)(a)) & ~0xFu, v, pc)
'''
out.append(HDR)
SPREG = {16, 17, 18, 19, 20, 21, 22, 23, 29, 30}
first_reload = True
for i, l in enumerate(L):
    s = l.strip()
    if 'a' in fl:
        l = re.sub(r'EENAT_(RD|WR|LQ|SQ)\((?=(?:\w+, )?ADD32\(\(\(uint32_t\)sp\), )', lambda m: f'EENAT_{m.group(1)}S(', l)
    if 'b' in fl:
        if s.startswith('auto reload = '):
            parts = re.findall(r'(\w+ = GPR_U64\(ctx, (\d+)\);)', l)
            keep = ' '.join(p for p, n in parts if int(n) not in SPREG)
            rest = ' '.join(x for x in re.findall(r'((?:f|vf)\d+ = ctx->\w+\[\d+\];|vacc = ctx->vu0_acc;)', l))
            first_reload = True; out.append(l); out.append('    auto reload_c = [&]() EENAT_INL { ' + keep + ' ' + rest + ' };'); continue
        if s == 'reload();':
            if first_reload: first_reload = False
            else: l = l.replace('reload();', 'reload_c();')
    if 'c' in fl:
        if re.match(r'ctx->(in_delay_slot|branch_pc) = ', s): continue
        m = re.match(r'ctx->pc = (0x[0-9A-Fa-f]+u);$', s)
        if m:
            nxt = next((x.strip() for x in L[i + 1:] if x.strip() and not x.strip().startswith('//')), '')
            if 'checkpointq(' in nxt:
                L[i + 1] = L[i + 1].replace('[&]() EENAT_INL { ', f'[&]() EENAT_INL {{ ctx->pc = {m.group(1)}; ', 1); continue
            if not (nxt.startswith('if (!env.call') or nxt.startswith('reload') or nxt == '}' or 'env.ovf' in nxt or 'env.brk' in nxt or nxt.startswith('return')):
                continue
    out.append(l)
open(dst, 'w').write('\n'.join(out))

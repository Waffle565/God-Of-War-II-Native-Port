"""fullcheck: insert tools/warp_hook.cpp into port/overrides/gow2_overrides.cpp (before gow2Pad2Read, poll call
before its returnTo). Idempotent. usage: python -I insert_hook.py"""
import os
H = os.path.dirname(os.path.abspath(__file__))
p = os.path.join(H, '..', '..', 'overrides', 'gow2_overrides.cpp')
s = open(p, encoding='utf-8', newline='').read()
if 'gow2WarpPoll' in s:
    print('already in'); raise SystemExit
nl = '\r\n' if '\r\n' in s else '\n'
add = open(os.path.join(H, 'warp_hook.cpp'), encoding='utf-8').read().replace('\r\n', '\n').replace('\n', nl)
a = '    void gow2Pad2Read(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)' + nl
assert s.count(a) == 1
s = s.replace(a, add + a)
b = '        std::memcpy(buffer, packet.data(), packet.size());' + nl + '        returnTo(ctx, 18u);'
assert s.count(b) == 1
s = s.replace(b, '        std::memcpy(buffer, packet.data(), packet.size());' + nl + '        gow2WarpPoll(rdram, ctx, runtime);' + nl + '        returnTo(ctx, 18u);')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('inserted, crlf' if nl == '\r\n' else 'inserted, lf')

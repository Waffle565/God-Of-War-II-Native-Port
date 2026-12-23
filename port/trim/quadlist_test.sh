#!/usr/bin/env bash
# gow2-trim: build + run quadlist_test.cpp (WSL g++ -O2, light: a second). usage: bash port/trim/quadlist_test.sh
cd "$(dirname "$0")"
python - <<'PY'
s = open('../../ext/PS2Recomp-trim/ps2xRuntime/src/lib/vu/ps2_vu1_pkt_mesh_unlit.inl', encoding='utf-8').read()
i = s.index('inline uint32_t quadList(')
b = s.index('{', i); d = 0; k = b
while True:
    d += {'{': 1, '}': -1}.get(s[k], 0)
    if d == 0: break
    k += 1
open('quadlist_fn.inc', 'w').write(s[i:k + 1] + '\n')
PY
wsl.exe -e sh -c "g++ -std=c++20 -O2 -o /tmp/quadlist_test quadlist_test.cpp && /tmp/quadlist_test"

#!/usr/bin/env bash
# Which GOW_GPU_MESH family changes the load-menu braziers (finding 2, docs/pcsx2-compare.md): one 60 s run per mask,
# the "Load Complete" frame against the exact path (GOW_GPU_MESH=0, run L3). usage: bisect_menu.sh <mask> ...
cd "$(dirname "$0")/../.."
for m in "$@"; do
  timeout 150 env CARD_FROM=port/pcsx2cmp/cards/rhodes.ps2 bash port/pcsx2cmp/portrun.sh bm_$m 60 "48:ldown,50:x,54:x" "56,57" \
    GOW_DEBUG_SAVE=99999 GOW_GPU_MESH=$m >/dev/null 2>&1
  python -I - "$m" <<'PY'
import sys; sys.path.insert(0, 'port/pcsx2cmp')
import imgcmp as ic, numpy as np
R = 'port/pcsx2cmp/runs/'
a = ic.norm(ic.read_png(R + 'L3/gow_pad_test_5.png'))[240:440, 0:200]
for f in ('gow_pad_test_0.png', 'gow_pad_test_1.png'):
    try:
        b = ic.norm(ic.read_png(R + f'bm_{sys.argv[1]}/' + f))[240:440, 0:200]
        print(sys.argv[1], f, 'brazier mad vs exact', round(float(np.abs(a - b).mean()), 2))
    except Exception as e:
        print(sys.argv[1], f, e)
PY
done

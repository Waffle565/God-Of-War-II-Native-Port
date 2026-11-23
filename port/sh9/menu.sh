#!/usr/bin/env bash
# gpu-sh9: the load-menu route (pcsx2cmp card -> Load -> slot list -> "Load Complete") with a given runner and env;
# brazier crop mean abs diff of the "Load Complete" frames vs the exact path's (run L3, GOW_GPU_MESH=0).
# usage: menu.sh <run> [ENV=V ...]   (PORTBIN=bin_xxx picks the runner copy under port/pcsx2cmp)
cd "$(dirname "$0")/../.."
r=$1; shift
timeout 200 env CARD_FROM=port/pcsx2cmp/cards/rhodes.ps2 bash port/pcsx2cmp/portrun.sh $r ${SECS:-60} "48:ldown,50:x,54:x" "${CAPS:-56,57}" \
  GOW_DEBUG_SAVE=99999 "$@" 2>&1 | tail -3
python -I - "$r" <<'PY'
import os, sys; sys.path.insert(0, 'port/pcsx2cmp')
import imgcmp as ic, numpy as np
R = 'port/pcsx2cmp/runs/'
a = ic.norm(ic.read_png(R + os.environ.get('MENUREF', 'L3/gow_pad_test_5.png')))  # gpu-sh10: MENUREF=<run>/<png>
for f in ('gow_pad_test_0.png', 'gow_pad_test_1.png'):
    try:
        b = ic.norm(ic.read_png(R + sys.argv[1] + '/' + f))
        print(sys.argv[1], f, 'brazier mad vs exact', round(float(np.abs(a[240:440, 0:200] - b[240:440, 0:200]).mean()), 2),
              'full', round(float(np.abs(a - b).mean()), 2))
    except Exception as e:
        print(sys.argv[1], f, e)
PY

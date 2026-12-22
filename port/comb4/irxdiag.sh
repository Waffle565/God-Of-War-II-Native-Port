#!/usr/bin/env bash
# gow2-comb4: PC diagnosis of the console Load hang (state 9, "IRX code reached at 989snd+0x177c"): BOG80 start card,
# PS2X_IOP_NATIVE_STATS=1, gow2-comb4 (bin_comb4) vs gow2-mipmesh 049f764 (bin_mip3, no gow2-ram). Compiled IRX
# instructions / irx lines -> port/comb4/runs/<tag>/run.log.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH"
for b in comb4 mip3; do
  FCBIN="$PWD/port/fullcheck/bin_$b" python -u port/comb4/lrun.py irx_$b BOG80 run PS2X_IOP_NATIVE_STATS=1; sleep 60
done
for b in comb4 mip3; do echo "== $b"; grep -aE "compiled|IRX code|irx_reached=[1-9]|snd989-declines|snd989-batch\] stops" port/comb4/runs/irx_$b/run.log | head -12 | cut -c1-220; done
echo IRXDIAG_DONE

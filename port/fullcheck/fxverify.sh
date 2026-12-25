#!/usr/bin/env bash
# gow2-fullcheck5: fight tees (with and without RAWCPU) on the runner with the RPC-pool fix (BIN=port/fullcheck/bin_fx)
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
take() { local t0=$(date +%s); until PC_LOCK_POLL=1 pc_lock_wait "gow2-fullcheck5 ($1)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 1; done; }
export BIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/${FXBIN:-bin_fx}"
for t in "fx_tee_r1 0x3FFF35 GOW_GS_HW_RAWCPU=1" "fx_tee_r0 0x3FFF35"; do
  take "fx tee"
  nice -n 19 bash port/cmp/tee.sh $t | head -6
  pc_lock_release
done
echo FX_DONE

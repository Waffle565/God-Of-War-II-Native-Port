#!/usr/bin/env bash
# gow2-fullcheck4: verify a runner (B=bin_rc: bloom fix + RT CLAMP-mode sprite clamp; P=prefix): CMBT12 / CMBT22 / PEGA50
# idle captures, then the GPU-mesh tees (GOW_GPU_MESH_TEE, with and without RAWCPU) on the Rhodes fight
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
take() { local t0=$(date +%s); until pc_lock_wait "gow2-fullcheck4 ($1)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 2; done; }
for L in ${LEVELS:-CMBT12 CMBT22 PEGA50}; do
  take "as3 $L"
  CARD_FROM=port/fullcheck/cards/st_$L.ps2 FCBIN="$PWD/port/fullcheck/${B:-bin_rc}" timeout 200 bash port/fullcheck/run_port.sh "$PWD/port/fullcheck/runs/${P:-rc}_$L" 80 '48:ldown,50:x,54:x' '62,64,66,68,70,72,74,76' | tail -1
  pc_lock_release
done
[ -n "${NOTEE:-}" ] && { echo AS3_DONE; exit 0; }
export BIN="$PWD/port/fullcheck/${B:-bin_rc}"
for t in "${P:-rc}_tee_r1 0x3FFF35 GOW_GS_HW_RAWCPU=1" "${P:-rc}_tee_r0 0x3FFF35"; do
  take "as3 tee"
  bash port/cmp/tee.sh $t | head -6
  pc_lock_release
done
echo AS3_DONE

#!/usr/bin/env bash
# gow2-meshcpu: port/partgpu/checks.sh one stage at a time with a gap for the fullcheck agent (coordinator 2026-11-29):
# after each stage wait until another holder has taken the PC lock and released it (max GAP_MAX s), then the next.
# usage: GOW_...=.. gapseq.sh <stages, e.g. "3 6 7 2 5 m"> (PCBIN / TAG from env; output port/partgpu/gapseq_$TAG.out)
cd "$(dirname "$0")/../.."
L=port/hw/pc_run.lock
export PC_LOCK_POLL=${PC_LOCK_POLL:-2}
for s in $1; do
  # gow2-partgpu: Cygwin df hangs for minutes here (2026-12-22); the stages' df checks read C:'s free GB from PowerShell instead
  export cfree=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r')
  [ "${cfree:-0}" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
  df() { printf 'Filesystem 1G-blocks Used Available Use%% Mounted\nC: 0 0 %sG 0%% /c\n' "$cfree"; }; export -f df
  PC_LOCK_POLL=${PC_LOCK_POLL:-3} ONLY=$s bash ${CHECKS:-port/partgpu/checks.sh}
  end=$((SECONDS + ${GAP_MAX:-900})); seen=0
  while [ $SECONDS -lt $end ]; do
    if [ -f $L ] && ! grep -qE "gow2-partgpu" $L; then seen=1; elif [ $seen = 1 ]; then break; fi
    sleep 5
  done
done
echo GAPSEQ_DONE

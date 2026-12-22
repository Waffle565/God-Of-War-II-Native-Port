#!/usr/bin/env bash
# gow2-c3: copy of port/comb4/gapseq.sh (checks port/c3/checks.sh). gow2-comb4: copy of port/mipmesh/gapseq.sh (checks port/comb4/checks.sh). gow2-meshcpu: port/comb4/checks.sh one stage at a time with a gap for the fullcheck agent (coordinator 2026-11-29):
# after each stage wait until another holder has taken the PC lock and released it (max GAP_MAX s), then the next.
# usage: GOW_...=.. gapseq.sh <stages, e.g. "3 6 7 2 5 m"> (PCBIN / TAG from env; output port/meshcpu/gapseq_$TAG.out)
cd "$(dirname "$0")/../.."
L=port/hw/pc_run.lock
for s in $1; do
  PC_LOCK_POLL=${PC_LOCK_POLL:-3} ONLY=$s bash ${CHECKS:-port/c3/checks.sh}
  end=$((SECONDS + ${GAP_MAX:-900})); seen=0
  while [ $SECONDS -lt $end ]; do
    if [ -f $L ] && ! grep -qE "gow2-c3" $L; then seen=1; elif [ $seen = 1 ]; then break; fi
    sleep 5
  done
done
echo GAPSEQ_DONE

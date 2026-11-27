#!/usr/bin/env bash
# gow2-cmp5: port PC runs (load flow, then gameplay captures) under the machine-wide PC run lock.
# usage: PORTBIN=bin_af port/cmp5/prun.sh <run> <card> [<run> <card> ...]   (CAPS / SECS / GUION env override)
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
pc_lock_wait "gow2-cmp5 (port runs)" 3600 || exit 1
trap 'pc_lock_release' EXIT INT TERM
export PORTBIN=${PORTBIN:-bin_af}
while [ $# -ge 2 ]; do
  CARD_FROM=$2 timeout 300 bash port/pcsx2cmp/portrun.sh "$1" ${SECS:-82} "${GUION:-48:ldown,50:x,54:x}" "${CAPS:-62,64,66,68,70,72,74,76}" GOW_DEBUG_SAVE=99999 "${@:3:0}" $PENV | tail -2
  grep "gow2-save.*game state" port/pcsx2cmp/runs/$1/run.log | tail -2
  shift 2
done
echo PRUN_DONE

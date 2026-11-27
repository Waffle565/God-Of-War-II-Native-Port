#!/usr/bin/env bash
# gow2-cmp5: PCSX2 GS dump replay (per-draw dumps) under the PC run lock. usage: port/cmp5/rep.sh <dump.gs> <out dir> [secs]
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
pc_lock_wait "gow2-cmp5 (gsreplay)" 7200 || exit 1
trap 'pc_lock_release' EXIT INT TERM
timeout 400 python -I ${GSREPLAY:-port/pcsx2cmp/gsreplay.py} "$1" "$2" "${3:-40}" ${4:-} ${5:-} 2>&1 | tail -3
echo REP_DONE

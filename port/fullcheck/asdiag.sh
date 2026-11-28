#!/usr/bin/env bash
# gow2-fullcheck3: CMBT12 grate glow diagnostic. usage: asdiag.sh <run name> <bin dir> [ENV=V ...]
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
N=$1; export FCBIN="$PWD/port/fullcheck/$2"; shift 2
t0=$(date +%s); until pc_lock_wait "gow2-fullcheck3 (asdiag $N)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 2; done
trap pc_lock_release EXIT
CARD_FROM=port/fullcheck/cards/st_${L:-CMBT12}.ps2 timeout 200 bash port/fullcheck/run_port.sh "$PWD/port/fullcheck/runs/$N" 80 '48:ldown,50:x,54:x' '62,64,66,68,70,72,74,76' "$@" | tail -1

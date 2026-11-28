#!/usr/bin/env bash
# gow2-fullcheck4: one idle-capture port run of a level with a runner + extra env (diagnostics), under the PC lock.
# usage: port/fullcheck/rcvar.sh <bin dir> <LEVEL> <run name> [ENV=VALUE ...]  -> runs/<run name>/
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
B=$1; L=$2; N=$3; shift 3
t0=$(date +%s); until pc_lock_wait "gow2-fullcheck4 ($N)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 2; done
trap 'pc_lock_release' EXIT
CARD_FROM=port/fullcheck/cards/st_$L.ps2 FCBIN="$PWD/port/fullcheck/$B" timeout 200 bash port/fullcheck/run_port.sh "$PWD/port/fullcheck/runs/$N" 80 '48:ldown,50:x,54:x' '62,64,66,68,70,72,74,76' "$@" | tail -1

#!/usr/bin/env bash
# gow2-ram sequence 3: PEGA40 forced warp from the Rhodes card on bin_ram2, and from the PEGA42 card on bin_fx (A/B).
cd "$(dirname "$0")/../.."
C=port/fullcheck/cards
CAPS='62,64,66,68,70,72,74,76,81,86,93,99,104,112,118'
r() { echo "== $1 $(date +%T)"; bash port/ram/run.sh "$@"; grep -h "rt-mem\] inv\|rt-mem\] ERR\|unhandled VIFcode\|missing-target\|gow2-warp\]" "port/ram/runs/$1/run.log" | sort | uniq -c | sort -rn | head -8 | cut -c1-200; grep "gow2-fps\]" "port/ram/runs/$1/run.log" | tail -1; sleep ${GAP:-60}; }
r p40_rh - 124 "48:ldown,50:x,54:x" $CAPS GOW_WARP=PEGA40
FCBIN=$PWD/port/fullcheck/bin_fx r p40_fx42 $C/st_PEGA42.ps2 124 "48:ldown,50:x,54:x" $CAPS GOW_WARP=PEGA40
FCBIN=$PWD/port/fullcheck/bin_fx r p40_fxrh - 124 "48:ldown,50:x,54:x" $CAPS GOW_WARP=PEGA40
echo SEQ3_DONE

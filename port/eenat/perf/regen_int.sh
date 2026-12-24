#!/bin/bash
# eenat-PERF: regenerate eenat-INT's hot lots with master's eegen (dirty-only write-back, direct calls, FPU / VU0 locals,
# rules a + c; Switch default on as INT's lot files).
# usage (Git Bash, main checkout): bash port/eenat/perf/regen_int.sh <INT lots dir> <out dir> [ADDR,ADDR,... left out]
#   e.g. bash port/eenat/perf/regen_int.sh /c/Users/lovas/Claude/gow2-wt/INT/port/eenat/lots port/eenat/build/regen3 \
#        13BEF8,183330,11F608,1789A8
# Functions come from each lot's EENAT_FN table; the left-out ones (COV's low-body-coverage list) leave the table.
set -euo pipefail
IN=$1; OUT=$2; SKIP=",${3:-},"
cd "$(dirname "$0")/../../.."
mkdir -p "$OUT"
for l in l01 l03 l05 l07 l08 l09 l13 l16 l17 l18; do
  fns=""
  for a in $(grep -oP '^\s*EENAT_FN\(\s*\K[0-9A-Fa-f]{6}' "$IN/$l.inc"); do
    case "$SKIP" in *",$a,"*|*",0x$a,"*) echo "$l: $a left out";; *) fns="$fns $a";; esac
  done
  EENAT_SWITCH_ON=1 python -I port/eenat/eegen.py --lot $l --out "$OUT/$l.inc" $fns
done

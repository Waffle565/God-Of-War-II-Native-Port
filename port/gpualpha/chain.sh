#!/bin/bash
# perf-gpualpha: one bench session (letters $1, default BSSB; REP_K from the env), post_check
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
MAXW=${MAXW:-7200} bash port/gpualpha/sess_gpualpha.sh ${1:-BSSB} > port/gpualpha/sess${2:-3}.out 2>&1
echo "sess${2:-3} done $(date +%T)"
pcheck port/gpualpha/post_check${2:-3}.out; echo "post_check${2:-3} rc $? $(date +%T)"

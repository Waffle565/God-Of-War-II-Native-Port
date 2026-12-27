#!/bin/bash
# perf-slotubo: session 3 (in game, crowd fight, letters $1, default bttbbttb), post_check
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
MAXW=7200 PLAY_SECS=230 bash port/slotubo/sess_slotubo.sh ${1:-bttbbttb} > port/slotubo/sess${2:-3}.out 2>&1
echo "sess${2:-3} done $(date +%T)"
pcheck port/slotubo/post_check${2:-3}.out; echo "post_check${2:-3} rc $? $(date +%T)"

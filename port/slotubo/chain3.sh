#!/bin/bash
# perf-slotubo: after chain1 (post_check2), session 3 = per-family split on the bench (update_slotubo2, BFOOFB, K=15), post_check
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
until grep -q "post_check2 rc" port/slotubo/chain1.out 2>/dev/null; do sleep 20; done
grep -q "post_check2 rc 0" port/slotubo/chain1.out || { echo "post_check2 not OK: stop"; exit 3; }
MAXW=7200 REP_K=15 bash port/slotubo/sess_slotubo2.sh ${1:-BFOOFB} > port/slotubo/sess3.out 2>&1
echo "sess3 done $(date +%T)"
pcheck port/slotubo/post_check3.out; echo "post_check3 rc $? $(date +%T)"

#!/bin/bash
# perf-gpucut: post_check of session 1 (if its first try timed out on the lock), session 2, post_check of session 2
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
if ! grep -q "POSTCHECK OK" port/gpucut/post_check1.out; then pcheck port/gpucut/post_check1.out || { echo "POSTCHECK1 not OK: stop"; exit 3; }; fi
echo "post_check1 OK $(date +%T)"
MAXW=7200 REP_K=15 TILE=2 bash port/gpucut/sess_gpucut2.sh BGGBXXB > port/gpucut/sess2.out 2>&1
echo "sess2 done $(date +%T)"
pcheck port/gpucut/post_check2.out; echo "post_check2 rc $? $(date +%T)"

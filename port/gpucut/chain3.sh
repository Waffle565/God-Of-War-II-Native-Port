#!/bin/bash
# perf-gpucut: session 3 (bench, per cut: A / T / K + B, K=15), post_check, session 4 (in game b / x, crowd fight), post_check
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
MAXW=7200 REP_K=15 TILE=2 bash port/gpucut/sess_gpucut2.sh ATKB > port/gpucut/sess3.out 2>&1
echo "sess3 done $(date +%T)"
pcheck port/gpucut/post_check3.out || { echo "POSTCHECK3 not OK: stop"; exit 3; }
echo "post_check3 OK $(date +%T)"
MAXW=7200 TILE=2 PLAY_SECS=230 bash port/gpucut/sess_gpucut2.sh bxxbbxxb > port/gpucut/sess4.out 2>&1
echo "sess4 done $(date +%T)"
pcheck port/gpucut/post_check4.out; echo "post_check4 rc $? $(date +%T)"

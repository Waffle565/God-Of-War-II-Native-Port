#!/bin/bash
# perf-slotubo: session 1 (bench image check B / T, REP_K=3, GOW_GPU_IMGHASH=1), post_check, session 2 (bench timing BTTB, K=15), post_check
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
MAXW=7200 REP_K=3 RXENV=GOW_GPU_IMGHASH=1 bash port/slotubo/sess_slotubo.sh BT > port/slotubo/sess1.out 2>&1
echo "sess1 done $(date +%T)"
pcheck port/slotubo/post_check1.out || { echo "POSTCHECK1 not OK: stop"; exit 3; }
echo "post_check1 OK $(date +%T)"
grep -q SESS_DONE port/slotubo/sess1.out || { echo "sess1 incomplete: stop"; exit 4; }
r1=$(ls port/slotubo/g*_B.img | tail -1); r2=$(ls port/slotubo/g*_T.img | tail -1)
python -I port/gpucut/imgcmp_con.py "$r1" "$r2" 37 | tail -2 | tee port/slotubo/imgcmp1.txt
grep -q "TOTAL identical \([0-9]*\) / \1$" port/slotubo/imgcmp1.txt || { echo "IMAGES DIFFER: stop before timing"; exit 5; }
MAXW=7200 REP_K=15 bash port/slotubo/sess_slotubo.sh BTTB > port/slotubo/sess2.out 2>&1
echo "sess2 done $(date +%T)"
pcheck port/slotubo/post_check2.out; echo "post_check2 rc $? $(date +%T)"

#!/bin/bash
# perf-cullsoa: console session (bench A/B inside update_cullsoa1) + post_check. usage: SEQ=BXXB bash port/cullsoa/chain1.sh <tag>
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
T=${1:-s1}
pcheck() { # <out>
  for i in 1 2 3 4 5 6 7 8; do
    bash "$PC" > "$1" 2>&1
    grep -q "POSTCHECK OK" "$1" && return 0
    grep -q "POSTCHECK FAIL" "$1" && return 3
  done; return 1; }
MAXW=${MAXW:-7200} REP_K=15 U=${U:-update_cullsoa1} XENV="${XENV:-GOW_VU1_CULLSOA=1}" bash port/cullsoa/sess_cullsoa.sh ${SEQ:-BXXB} > port/cullsoa/sess_$T.out 2>&1
echo "sess $T done $(date +%T) rc $?"
pcheck port/cullsoa/post_$T.out; echo "post_check $T rc $? $(date +%T)"

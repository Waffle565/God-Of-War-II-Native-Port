#!/bin/bash
# perf-shufuse: console sessions: s1 image check (B F, REP_K=3, GOW_GPU_IMGHASH=1), s2 timing (B F F B, K=15, one package);
# post_check after each (default update_irxfix read back, env.txt / captures removed, user saves of both games, POSTCHECK)
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { for i in 1 2 3 4 5 6 7 8; do bash "$PC" > "$1" 2>&1; grep -q "POSTCHECK OK" "$1" && return 0; grep -q "POSTCHECK FAIL" "$1" && return 3; done; return 1; }
if [ "${SKIP1:-0}" != 1 ]; then
  REP_K=3 RXENV=GOW_GPU_IMGHASH=1 MAXW=${MAXW:-14400} bash port/shufuse/sess_shufuse.sh BF > port/shufuse/sess1.out 2>&1
  echo "sess1 done $(date +%T)"; pcheck port/shufuse/post_check1.out; r=$?; echo "post_check1 rc $r $(date +%T)"; [ $r = 0 ] || exit 1
  grep -q SESS_DONE port/shufuse/sess1.out || exit 1
  [ "${ONLY1:-0}" = 1 ] && exit 0
fi
REP_K=15 MAXW=${MAXW:-14400} bash port/shufuse/sess_shufuse.sh BFFB > port/shufuse/sess2.out 2>&1
echo "sess2 done $(date +%T)"; pcheck port/shufuse/post_check2.out; echo "post_check2 rc $? $(date +%T)"

#!/bin/bash
# perf-shufuse: second console pair on update_shufuse2: s3 image check of M (GOW_GPU_CUT_SHUFFUSE_FULLMASK, REP_K=3,
# GOW_GPU_IMGHASH=1; compare with g01_B), s4 timing B M M B (K=15, one package); post_check after each
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { for i in 1 2 3 4 5 6 7 8; do bash "$PC" > "$1" 2>&1; grep -q "POSTCHECK OK" "$1" && return 0; grep -q "POSTCHECK FAIL" "$1" && return 3; done; return 1; }
export U=update_shufuse2
REP_K=3 RXENV=GOW_GPU_IMGHASH=1 MAXW=${MAXW:-14400} bash port/shufuse/sess_shufuse2.sh M > port/shufuse/sess3.out 2>&1
echo "sess3 done $(date +%T)"; pcheck port/shufuse/post_check3.out; r=$?; echo "post_check3 rc $r $(date +%T)"; [ $r = 0 ] || exit 1
grep -q SESS_DONE port/shufuse/sess3.out || exit 1
REP_K=15 MAXW=${MAXW:-14400} bash port/shufuse/sess_shufuse2.sh BMMB > port/shufuse/sess4.out 2>&1
echo "sess4 done $(date +%T)"; pcheck port/shufuse/post_check4.out; echo "post_check4 rc $? $(date +%T)"
